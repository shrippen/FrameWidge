//! Charge control: keeps the EC's charge limit and charge rate at the
//! configured values. The EC forgets them on some events (firmware
//! update, battery disconnect), so they are written again every few minutes.
//!
//! A limit switched off is left as it is, like framework-control does.
//!
//! "Charge full once" lifts the limit until the battery is full. It lives
//! in memory only and never touches the config: after a crash or a restart
//! the configured limit is simply written again.

use crate::config::{BatteryConfig, CHARGE_LIMIT_MAX, CHARGE_LIMIT_MIN};
use crate::sysfs::{self, Battery};
use crate::tool::Tool;
use std::sync::{Mutex, MutexGuard};
use std::time::{Duration, Instant};

const REAPPLY: Duration = Duration::from_secs(10 * 60);
/// A failed write is tried again this soon, a few times; an EC that never
/// takes it (unsupported laptop) would fill the journal otherwise.
const RETRY: Duration = Duration::from_secs(20);
const RETRIES: u32 = 3;
/// A write that failed after this long hung. It held up the control loop, so
/// the fans, and is not tried again soon.
const HUNG: Duration = Duration::from_secs(5);

/// Charge rate in C, in the 0.05 steps of the widget's slider.
const RATE_STEP: f32 = 0.05;
const RATE_MAX: f32 = 1.0;

const FULL_PCT: u32 = 100;
/// A battery that never reports 100 % must not keep the limit lifted. A day
/// is enough even at the slowest charge rate (0.05 C, 20 h).
const FULL_CHARGE_MAX: Duration = Duration::from_secs(24 * 60 * 60);
/// Time asleep that counts as a sleep, not as rounding between two clocks.
const SLEEP_MIN: Duration = Duration::from_secs(2);

#[derive(Default)]
pub struct Charge {
    limit: Applied<u8>,
    /// Rate in RATE_STEPs (integers compare exactly) and the SoC it starts at.
    rate: Applied<(u32, Option<u8>)>,
}

impl Charge {
    pub fn step(&mut self, tool: &Tool, battery: &BatteryConfig, limit: LimitMode) {
        let wanted_limit = limit_of(battery).map(|v| match limit {
            LimitMode::Configured => v,
            LimitMode::Lifted => CHARGE_LIMIT_MAX,
        });
        self.limit.keep(wanted_limit, |v| tool.set_charge_limit(*v));

        let wanted_rate = battery
            .charge_rate_c
            .as_ref()
            .and_then(|s| s.active())
            .map(|c| {
                let steps = (c.clamp(RATE_STEP, RATE_MAX) / RATE_STEP).round() as u32;
                (steps, battery.charge_rate_soc_threshold_pct)
            });
        self.rate.keep(wanted_rate, |(steps, soc)| {
            tool.set_charge_rate(*steps as f32 * RATE_STEP, *soc)
        });
    }
}

/// The configured limit, if switched on.
fn limit_of(battery: &BatteryConfig) -> Option<u8> {
    battery
        .charge_limit_max_pct
        .as_ref()
        .and_then(|s| s.active())
        .map(|v| (*v).clamp(CHARGE_LIMIT_MIN, CHARGE_LIMIT_MAX))
}

/// Writes the configured limit once, for when the control loop is gone.
pub fn restore_limit(tool: &Tool, battery: &BatteryConfig) -> Result<(), String> {
    match limit_of(battery) {
        Some(v) => tool.set_charge_limit(v),
        None => Ok(()),
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum LimitMode {
    Configured,
    Lifted,
}

/// A moment on the clock that stops while the laptop sleeps and on the one
/// that runs on.
#[derive(Debug, Clone, Copy)]
struct Moment {
    awake: Instant,
    boot: Duration,
}

impl Moment {
    fn now() -> Option<Moment> {
        Some(Moment {
            awake: Instant::now(),
            boot: sysfs::since_boot()?,
        })
    }
}

/// "Charge full once": running since then, or not at all.
#[derive(Default)]
pub struct FullCharge {
    since: Mutex<Option<Moment>>,
}

impl FullCharge {
    pub fn start(&self, battery: &BatteryConfig, now: &Battery) -> Result<(), String> {
        if limit_of(battery).is_none_or(|v| v >= CHARGE_LIMIT_MAX) {
            return Err("no charge limit to lift".into());
        }
        if now.ac_present != Some(true) {
            return Err("connect the charger first".into());
        }
        if now.percentage.is_some_and(|p| p >= FULL_PCT) {
            return Err("the battery is full".into());
        }
        *self.lock() = Some(Moment::now().ok_or("cannot read the time since boot")?);
        Ok(())
    }

    pub fn cancel(&self) {
        *self.lock() = None;
    }

    pub fn running(&self) -> bool {
        self.lock().is_some()
    }

    /// Ends it when its time has come; returns the limit to keep now.
    /// `read` (sysfs) is only called while it runs.
    pub fn watch(&self, battery: &BatteryConfig, read: impl FnOnce() -> Battery) -> LimitMode {
        if !self.running() {
            return LimitMode::Configured;
        }

        // Read before locking: D-Bus calls wait for the lock.
        let (now, status) = (Moment::now(), read());
        let mut since = self.lock();
        let Some(start) = *since else {
            return LimitMode::Configured;
        };

        if let Some(reason) = over(start, now, battery, &status) {
            eprintln!("<6>battery: full charge ended: {reason}");
            *since = None;
            return LimitMode::Configured;
        }
        LimitMode::Lifted
    }

    fn lock(&self) -> MutexGuard<'_, Option<Moment>> {
        self.since.lock().unwrap_or_else(|e| e.into_inner())
    }
}

/// Why a full charge begun at `start` is over; `None`: it is not.
fn over(
    start: Moment,
    now: Option<Moment>,
    battery: &BatteryConfig,
    status: &Battery,
) -> Option<&'static str> {
    if status.percentage.is_some_and(|p| p >= FULL_PCT) {
        return Some("battery full");
    }
    if status.ac_present != Some(true) {
        return Some("charger unplugged");
    }
    if limit_of(battery).is_none() {
        return Some("limit switched off");
    }

    let Some(now) = now else {
        return Some("cannot read the time since boot");
    };
    let awake = now.awake.duration_since(start.awake);
    // Nobody saw whether the charger was unplugged meanwhile.
    if now.boot.saturating_sub(start.boot) > awake + SLEEP_MIN {
        return Some("the laptop slept");
    }
    (awake >= FULL_CHARGE_MAX).then_some("took too long")
}

/// Failures in a row after one more, which took `took`.
fn failed(before: u32, took: Duration) -> u32 {
    if took >= HUNG {
        return RETRIES + 1;
    }
    before.saturating_add(1)
}

/// Last value written and when.
struct Applied<T> {
    value: Option<T>,
    at: Option<Instant>,
    /// Failed writes of this value in a row.
    failures: u32,
}

impl<T> Default for Applied<T> {
    fn default() -> Self {
        Applied {
            value: None,
            at: None,
            failures: 0,
        }
    }
}

impl<T: PartialEq + Clone + std::fmt::Debug> Applied<T> {
    /// Writes `wanted` when it changed or REAPPLY passed; `None` forgets the last value.
    fn keep(&mut self, wanted: Option<T>, write: impl FnOnce(&T) -> Result<(), String>) {
        let Some(wanted) = wanted else {
            *self = Applied::default();
            return;
        };

        let same = self.value.as_ref() == Some(&wanted);
        let due = self.at.is_none_or(|t| t.elapsed() >= self.wait());
        if same && !due {
            return;
        }

        let before = if same { self.failures } else { 0 };
        let start = Instant::now();
        self.failures = match write(&wanted) {
            Ok(()) => 0,
            Err(e) => {
                eprintln!("<4>battery: {wanted:?}: {e}");
                failed(before, start.elapsed())
            }
        };
        self.value = Some(wanted);
        self.at = Some(Instant::now());
    }

    /// Time until the value is written again.
    fn wait(&self) -> Duration {
        if (1..=RETRIES).contains(&self.failures) {
            RETRY
        } else {
            REAPPLY
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::cell::Cell;

    fn limited() -> BatteryConfig {
        serde_json::from_str(r#"{"charge_limit_max_pct":{"enabled":true,"value":80}}"#).unwrap()
    }

    fn charging(percentage: Option<u32>) -> Battery {
        Battery {
            percentage,
            ac_present: Some(true),
            ..Battery::default()
        }
    }

    #[test]
    fn full_charge_ends_in_every_case() {
        let start = Moment::now().unwrap();
        // `awake` later, having slept `asleep` in between.
        let later = |awake, asleep| {
            Some(Moment {
                awake: start.awake + awake,
                boot: start.boot + awake + asleep,
            })
        };
        let soon = later(Duration::from_secs(60), Duration::ZERO);
        assert_eq!(over(start, soon, &limited(), &charging(Some(99))), None);
        assert_eq!(over(start, soon, &limited(), &charging(None)), None);

        let ends = |now, config: &BatteryConfig, status| over(start, now, config, &status);
        assert!(ends(soon, &limited(), charging(Some(100))).is_some());
        assert!(ends(soon, &limited(), Battery::default()).is_some());
        assert!(ends(soon, &BatteryConfig::default(), charging(Some(99))).is_some());
        assert!(ends(None, &limited(), charging(Some(99))).is_some());

        let slept = later(Duration::from_secs(60), Duration::from_secs(600));
        assert!(
            ends(slept, &limited(), charging(Some(99))).is_some(),
            "unplugged and plugged in again while asleep"
        );
        let day = later(FULL_CHARGE_MAX, Duration::ZERO);
        assert!(
            ends(day, &limited(), charging(Some(99))).is_some(),
            "a battery that stops at 99 %"
        );
    }

    #[test]
    fn writes_on_change_only() {
        let writes = Cell::new(0);
        let mut a = Applied::<u8>::default();
        let write = |_: &u8| {
            writes.set(writes.get() + 1);
            Ok(())
        };

        a.keep(Some(80), write);
        a.keep(Some(80), write);
        assert_eq!(writes.get(), 1);

        a.keep(Some(90), write);
        assert_eq!(writes.get(), 2);

        a.keep(None, write);
        a.keep(Some(90), write);
        assert_eq!(writes.get(), 3, "switching back on writes again");
    }

    #[test]
    fn failed_write_waits_for_reapply() {
        let writes = Cell::new(0);
        let mut a = Applied::<u8>::default();
        let fail = |_: &u8| {
            writes.set(writes.get() + 1);
            Err("EC busy".to_string())
        };

        a.keep(Some(80), fail);
        a.keep(Some(80), fail);
        assert_eq!(writes.get(), 1);

        // Soon again at first, then only with REAPPLY.
        let mut waits = Vec::new();
        for _ in 0..5 {
            waits.push(a.wait());
            a.at = None;
            a.keep(Some(80), fail);
        }
        // A hanging tool would stop the fan control again and again.
        a.failures = failed(0, HUNG);
        assert_eq!(a.wait(), REAPPLY);
        assert_eq!(waits, [RETRY, RETRY, RETRY, REAPPLY, REAPPLY]);
    }
}
