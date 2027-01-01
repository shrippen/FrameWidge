//! The one control loop: steps the fans, the charge settings and the
//! history, each at its own interval, and applies a preset when the power
//! source changes. A tick reads the sensors once if a due step needs them
//! (the history, a curve, a manual duty now and then), before any step acts.
//!
//! One loop instead of a thread per task: the steps share one reading,
//! and the order (read, then act) stays fixed.

use crate::battery::Charge;
use crate::calibration::{self, Run, Status};
use crate::config::{FanConfig, PowerSource};
use crate::fan::Fans;
use crate::sensors::Thermal;
use crate::App;
use std::sync::atomic::Ordering;
use std::thread;
use std::time::{Duration, Instant};

const CHARGE_EVERY: Duration = Duration::from_secs(1);
const TELEMETRY_MIN: Duration = Duration::from_secs(1);
/// Shortest sleep; a curve may ask for 100 ms.
const TICK_MIN: Duration = Duration::from_millis(100);

pub fn run(app: &App) {
    let mut fans = Fans::default();
    let mut charge = Charge::default();
    let mut run_now: Option<Run> = None;
    let mut source: Option<PowerSource> = None;

    let now = Instant::now();
    let (mut fan_due, mut charge_due, mut telemetry_due) = (now, now, now);

    loop {
        let now = Instant::now();

        // The preset switch only reacts to a change, not to the state at
        // start, so a curve chosen by hand stays until the next plug event.
        if let Some(current) = app.power_source() {
            if source.is_some_and(|before| before != current) {
                app.apply_preset_for(current);
            }
            source = Some(current);
        }

        let cfg = app.config();
        // Started or cancelled just now: act on this tick.
        let calibrating = app.calibration.running();
        let fan_step = now >= fan_due || calibrating != run_now.is_some();
        let telemetry_step = now >= telemetry_due;

        // Without the EC hwmon driver a reading is a framework_tool call:
        // read only when a due step uses it, not on every tick.
        let needed = telemetry_step || (fan_step && (calibrating || fans.needs_reading(&cfg.fan)));
        let thermal = if needed {
            app.thermal()
        } else {
            Ok(Thermal::default())
        };

        if fan_step {
            // As decided above: the reading was taken for it.
            let next = if calibrating {
                calibrate(app, &mut fans, &mut run_now, &thermal)
            } else {
                user_mode(app, &mut fans, &mut run_now, &cfg.fan, &thermal)
            };
            app.heat_guard.store(fans.guarding(), Ordering::Relaxed);
            fan_due = now + next;
        }

        if now >= charge_due {
            let limit = app.full_charge.watch(&cfg.battery, || app.battery());
            charge.step(&app.tool, &cfg.battery, limit);
            charge_due = now + CHARGE_EVERY;
        }

        if telemetry_step {
            if let Ok(t) = &thermal {
                app.record(t, cfg.telemetry.retain_seconds);
            }
            telemetry_due = now + Duration::from_millis(cfg.telemetry.poll_ms).max(TELEMETRY_MIN);
        }

        let next = fan_due.min(charge_due).min(telemetry_due);
        thread::sleep(next.saturating_duration_since(Instant::now()).max(TICK_MIN));
    }
}

/// The mode the user chose; returns when the next step is due.
fn user_mode(
    app: &App,
    fans: &mut Fans,
    run_now: &mut Option<Run>,
    cfg: &FanConfig,
    thermal: &Result<Thermal, String>,
) -> Duration {
    // A calibration was cancelled since the last step.
    if run_now.take().is_some() {
        fans.release(&app.tool);
    }
    match thermal {
        Ok(t) => fans.step(&app.tool, cfg, t),
        Err(e) => fans.step_blind(&app.tool, cfg, e),
    }
}

/// One step of the calibration; its end hands the fans back.
fn calibrate(
    app: &App,
    fans: &mut Fans,
    run_now: &mut Option<Run>,
    thermal: &Result<Thermal, String>,
) -> Duration {
    let run = run_now.get_or_insert_default();
    let saved = match run.step(&app.tool, thermal) {
        Ok(None) => {
            app.calibration.report(run.status());
            return calibration::TICK;
        }
        Ok(Some(table)) => app.update_config(&calibration::patch(&table)).map(drop),
        Err(e) => Err(e),
    };

    let end = match saved {
        Ok(()) => Status::done(),
        Err(e) => Status::failed(e),
    };
    eprintln!("<6>fan: calibration ended: {:?} {}", end.state, end.error);
    *run_now = None;
    fans.release(&app.tool);
    app.calibration.report(end);
    calibration::TICK
}
