//! Fan control: manual duty or a temperature curve with hysteresis and
//! rate limits, globally or per fan. The control loop calls `step`.
//!
//! The curve state machine follows framework-control's
//! `service/src/tasks/fan_curve.rs` (MIT).

use crate::config::{Curve, FanConfig, FanMode, Override, PCT_MAX};
use crate::heat::Guard;
use crate::sensors::{self, Thermal};
use crate::tool::{Fan, Tool};
use std::collections::{BTreeMap, HashMap};
use std::time::Duration;

/// Step interval outside curve mode: picks up a changed setting quickly.
pub const IDLE_POLL: Duration = Duration::from_millis(500);

/// Steps without a temperature before a curve hands the fans to the EC.
const BLIND_STEPS: u32 = 3;

/// Who is set by what. A change starts afresh.
#[derive(PartialEq)]
struct Topology {
    mode: FanMode,
    /// There is a setting for all fans in this mode.
    global: bool,
    /// The fans are set one by one.
    single: bool,
    /// Fans with a setting of their own in this mode.
    own: Vec<u32>,
}

#[derive(Default)]
pub struct Fans {
    last: Option<Topology>,
    applied: HashMap<Fan, u32>,
    steppers: HashMap<Fan, Stepper>,
    /// Handing the fans to the EC failed; try again next step.
    auto_pending: bool,
    /// Steps in a row without a temperature reading.
    blind_steps: u32,
    /// The fan count, once two readings in a row agreed on it; it does not change.
    fan_count: Option<usize>,
    /// Fans in the last reading that showed any, not yet confirmed.
    fans_seen: Option<usize>,
    guard: Guard,
}

impl Fans {
    /// Whether the next step uses a reading: a curve its temperatures,
    /// per-fan manual duties the fan count until two readings agreed on it,
    /// every manual duty a look at the temperature now and then.
    pub fn needs_reading(&self, fan: &FanConfig) -> bool {
        match fan.mode {
            FanMode::Curve => true,
            FanMode::Manual => {
                (!fan.overrides.is_empty() && self.fan_count.is_none()) || self.guard.due(fan)
            }
            FanMode::Disabled => false,
        }
    }

    /// One control step; returns when the next one is due.
    pub fn step(&mut self, tool: &Tool, fan: &FanConfig, thermal: &Thermal) -> Duration {
        // A reading without a single temperature (every sensor faulty) is no reading.
        if fan.mode == FanMode::Curve && thermal.temps.is_empty() {
            return self.step_blind(tool, fan, "no sensor reports a temperature");
        }
        self.blind_steps = 0;
        self.note_fans(thermal.fans.len());

        if self.too_hot(tool, fan, thermal) {
            return IDLE_POLL;
        }

        // A new mode or topology starts the curve from the current reading.
        let topology = Topology::of(fan);
        let changed = self.last.as_ref() != Some(&topology);
        // A fan nothing sets now must not stay at its last duty.
        let hand_over = topology.has_gaps() && (changed || self.auto_pending);
        if changed || hand_over {
            self.applied.clear();
            self.steppers.clear();
        }
        if hand_over {
            self.hand_to_ec(tool);
        }

        match fan.mode {
            FanMode::Disabled => {
                if changed || self.auto_pending {
                    self.hand_to_ec(tool);
                }
            }
            FanMode::Manual => self.manual(tool, fan, self.fan_count.unwrap_or(0)),
            FanMode::Curve => self.curve(tool, fan, thermal),
        }
        self.last = Some(topology);

        match (fan.mode, &fan.curve) {
            (FanMode::Curve, Some(c)) => Duration::from_millis(c.poll_ms),
            _ => IDLE_POLL,
        }
    }

    /// A step without a temperature (`error`: why). Manual and Auto need none.
    /// A curve has nothing to follow: after BLIND_STEPS the EC's own curve
    /// takes over, and the curve starts afresh once readings return.
    pub fn step_blind(&mut self, tool: &Tool, fan: &FanConfig, error: &str) -> Duration {
        if fan.mode != FanMode::Curve {
            return self.step(tool, fan, &Thermal::default());
        }

        self.guard = Guard::default();
        self.blind_steps = self.blind_steps.saturating_add(1);
        if self.blind_steps == 1 {
            eprintln!("<4>fan: no temperature: {error}");
        }
        let handover = self.blind_steps == BLIND_STEPS;
        if handover || (self.blind_steps > BLIND_STEPS && self.auto_pending) {
            if handover {
                eprintln!("<4>fan: no temperature; the EC's own curve takes over");
            }
            self.release(tool);
        }
        IDLE_POLL
    }

    /// Leaves the fans to the EC while it is too hot for the manual duty.
    fn too_hot(&mut self, tool: &Tool, fan: &FanConfig, thermal: &Thermal) -> bool {
        let before = self.guard.hot();
        let hot = self.guard.check(fan, thermal);
        // `release` forgets the duty, so it is set again once cool.
        if hot && (!before || self.auto_pending) {
            self.release(tool);
        }
        hot
    }

    /// Too hot for the manual duty: the EC has the fans.
    pub fn guarding(&self) -> bool {
        self.guard.hot()
    }

    /// Hands the fans to the EC and forgets what was set, so that the next
    /// step applies the user's mode afresh. For whoever else set a duty.
    pub fn release(&mut self, tool: &Tool) {
        self.applied.clear();
        self.steppers.clear();
        self.last = None;
        self.hand_to_ec(tool);
    }

    /// Learns the fan count from a reading (0: none taken). A fan that failed
    /// to read hides the ones after it, so a count needs two readings in a
    /// row to agree, and a lower one later does not replace it.
    fn note_fans(&mut self, count: usize) {
        if count == 0 {
            return;
        }
        if self.fans_seen == Some(count) || self.fan_count.is_some_and(|known| count > known) {
            self.fan_count = Some(self.fan_count.map_or(count, |known| known.max(count)));
        }
        self.fans_seen = Some(count);
    }

    /// Hands the fans to the EC; a failure is retried on the next step.
    fn hand_to_ec(&mut self, tool: &Tool) {
        let result = tool.auto_fan();
        self.auto_pending = result.is_err();
        log_err(result);
    }

    fn manual(&mut self, tool: &Tool, fan: &FanConfig, fan_count: usize) {
        let global = fan.manual.as_ref().map(|m| m.duty_pct.min(PCT_MAX));

        if fan.overrides.is_empty() {
            // Without a duty the fans are the EC's, see `has_gaps`.
            if let Some(duty) = global {
                self.apply(tool, Fan::All, duty);
            }
            return;
        }

        for i in 0..fan_count as u32 {
            let own = fan
                .overrides
                .iter()
                .find(|o| o.index == i)
                .and_then(|o| o.manual.as_ref());
            let duty = own.map(|m| m.duty_pct.min(PCT_MAX)).or(global);
            if let Some(duty) = duty {
                self.apply(tool, Fan::Index(i), duty);
            }
        }
    }

    fn curve(&mut self, tool: &Tool, fan: &FanConfig, thermal: &Thermal) {
        if fan.overrides.is_empty() {
            let Some(curve) = &fan.curve else {
                return;
            };
            self.follow(tool, Fan::All, curve, &thermal.temps);
            return;
        }

        // A fan that fails to read hides the ones after it. So also the known
        // ones, and those already set: none may stay at its last duty.
        let known = self.fan_count.unwrap_or(0).max(thermal.fans.len()) as u32;
        let set = self.steppers.keys().filter_map(|fan| match fan {
            Fan::Index(i) => Some(i + 1),
            Fan::All => None,
        });
        for i in 0..set.max().unwrap_or(0).max(known) {
            let own = fan
                .overrides
                .iter()
                .find(|o| o.index == i)
                .and_then(|o| o.curve.as_ref());
            let Some(curve) = own.or(fan.curve.as_ref()) else {
                continue;
            };
            self.follow(tool, Fan::Index(i), curve, &thermal.temps);
        }
    }

    fn follow(&mut self, tool: &Tool, fan: Fan, curve: &Curve, temps: &BTreeMap<String, i32>) {
        let Some(temp) = sensors::hottest(temps, &curve.sensors) else {
            return;
        };
        let stepper = self.steppers.entry(fan).or_default();
        let Some(duty) = stepper.next(temp, curve) else {
            return;
        };

        match tool.set_fan_duty(fan, duty) {
            Ok(()) => stepper.applied = Some(duty),
            Err(e) => eprintln!("<4>fan {fan:?}: {e}"),
        }
    }

    /// Sets `duty` unless it is already set.
    fn apply(&mut self, tool: &Tool, fan: Fan, duty: u32) {
        if self.applied.get(&fan) == Some(&duty) {
            return;
        }
        match tool.set_fan_duty(fan, duty) {
            Ok(()) => {
                self.applied.insert(fan, duty);
            }
            Err(e) => eprintln!("<4>fan {fan:?}: {e}"),
        }
    }
}

impl Topology {
    fn of(fan: &FanConfig) -> Topology {
        let own = |o: &&Override| match fan.mode {
            FanMode::Disabled => false,
            FanMode::Manual => o.manual.is_some(),
            FanMode::Curve => o.curve.is_some(),
        };
        Topology {
            mode: fan.mode,
            global: match fan.mode {
                FanMode::Disabled => false,
                FanMode::Manual => fan.manual.is_some(),
                FanMode::Curve => fan.curve.is_some(),
            },
            single: !fan.overrides.is_empty(),
            own: fan.overrides.iter().filter(own).map(|o| o.index).collect(),
        }
    }

    /// Whether some fan may be set by nothing. In Auto `step` hands over itself.
    fn has_gaps(&self) -> bool {
        self.mode != FanMode::Disabled && (self.single || !self.global)
    }
}

/// Hysteresis and rate-limit state of one fan.
#[derive(Default)]
struct Stepper {
    /// Duty last set on the fan.
    applied: Option<u32>,
    /// Curve duty the fan is heading to.
    target: Option<u32>,
    /// Temperature when `target` was taken; drops are measured from here.
    target_temp: i32,
}

impl Stepper {
    /// Duty to set now, or `None` to keep the current one.
    fn next(&mut self, temp: i32, curve: &Curve) -> Option<u32> {
        let wanted = duty_at(temp, &curve.points);

        // Rising: follow at once. Falling: only once below the hysteresis band.
        let take = match self.target {
            None => true,
            Some(current) if wanted > current => true,
            Some(current) if wanted < current => {
                curve.hysteresis_c == 0
                    || temp >= self.target_temp
                    || temp <= self.target_temp - curve.hysteresis_c as i32
            }
            Some(_) => false,
        };
        if take {
            self.target = Some(wanted);
            self.target_temp = temp;
        }

        let target = self.target?;
        let next = match self.applied {
            None => target,
            Some(prev) if target >= prev => {
                step_toward(prev, target, curve.rate_limit_pct_per_step)
            }
            Some(prev) => step_toward(
                prev,
                target,
                curve
                    .rate_limit_down_pct_per_step
                    .unwrap_or(curve.rate_limit_pct_per_step),
            ),
        };

        (self.applied != Some(next)).then_some(next)
    }
}

/// Linear interpolation over `points`, framed by [0,0] and [100,100].
fn duty_at(temp: i32, points: &[[u32; 2]]) -> u32 {
    let temp = temp as f64;
    let curve: Vec<[u32; 2]> = [[0, 0]]
        .into_iter()
        .chain(points.iter().copied())
        .chain([[100, 100]])
        .collect();

    for pair in curve.windows(2) {
        let (x1, y1) = (pair[0][0] as f64, pair[0][1] as f64);
        let (x2, y2) = (pair[1][0] as f64, pair[1][1] as f64);

        if temp <= x1 {
            return y1 as u32;
        }
        if temp > x2 {
            continue;
        }
        if x2 == x1 {
            return y2 as u32;
        }
        return (y1 + (temp - x1) / (x2 - x1) * (y2 - y1)).round() as u32;
    }

    PCT_MAX
}

fn step_toward(current: u32, target: u32, max_step: u32) -> u32 {
    if target > current {
        current.saturating_add(max_step).min(target)
    } else {
        current.saturating_sub(max_step).max(target)
    }
}

fn log_err(result: Result<(), String>) {
    if let Err(e) = result {
        eprintln!("<4>fan: {e}");
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn curve(points: Vec<[u32; 2]>, hysteresis_c: u32, rate: u32) -> Curve {
        Curve {
            points,
            hysteresis_c,
            rate_limit_pct_per_step: rate,
            ..Curve::default()
        }
    }

    #[test]
    fn fan_count_needs_two_matching_readings() {
        // A read error on fan2 makes one reading show a single fan; taken
        // for good, the second fan's duty would never be set.
        let mut fans = Fans::default();
        fans.note_fans(1);
        assert_eq!(fans.fan_count, None);
        fans.note_fans(2);
        assert_eq!(fans.fan_count, None);
        fans.note_fans(0);
        fans.note_fans(2);
        assert_eq!(fans.fan_count, Some(2));
        fans.note_fans(1);
        assert_eq!(
            fans.fan_count,
            Some(2),
            "a later short reading does not lower it"
        );
    }

    #[test]
    fn interpolates_between_implied_anchors() {
        let points = [[40, 20], [60, 40], [75, 80]];
        assert_eq!(duty_at(0, &points), 0);
        assert_eq!(duty_at(20, &points), 10);
        assert_eq!(duty_at(50, &points), 30);
        assert_eq!(duty_at(87, &points), 90);
        assert_eq!(duty_at(100, &points), 100);
        assert_eq!(duty_at(120, &points), 100);
        assert_eq!(duty_at(50, &[]), 50);
    }

    #[test]
    fn rate_limit_steps() {
        assert_eq!(step_toward(30, 50, 10), 40);
        assert_eq!(step_toward(30, 35, 10), 35);
        assert_eq!(step_toward(50, 30, 10), 40);
        assert_eq!(step_toward(30, 80, 100), 80);
    }

    #[test]
    fn stepper_applies_once_then_holds() {
        let c = curve(vec![[40, 20], [60, 40]], 0, 100);
        let mut s = Stepper::default();
        assert_eq!(s.next(50, &c), Some(30));
        s.applied = Some(30);
        assert_eq!(s.next(50, &c), None);
    }

    #[test]
    fn stepper_hysteresis_holds_small_drops() {
        let c = curve(vec![[40, 20], [60, 40]], 5, 100);
        let mut s = Stepper::default();
        assert_eq!(s.next(60, &c), Some(40));
        s.applied = Some(40);
        assert_eq!(s.next(58, &c), None, "2 °C drop is inside the 5 °C band");
        assert_eq!(s.next(54, &c), Some(34));
    }

    #[test]
    fn stepper_rises_at_once_within_rate_limit() {
        let c = curve(vec![[40, 20], [60, 80]], 0, 10);
        let mut s = Stepper {
            applied: Some(20),
            ..Stepper::default()
        };
        assert_eq!(s.next(60, &c), Some(30));
    }

    #[test]
    fn stepper_separate_down_rate() {
        let mut c = curve(vec![[40, 20], [60, 80]], 0, 100);
        c.rate_limit_down_pct_per_step = Some(5);
        let mut s = Stepper {
            applied: Some(80),
            ..Stepper::default()
        };
        assert_eq!(s.next(40, &c), Some(75));
    }
}
