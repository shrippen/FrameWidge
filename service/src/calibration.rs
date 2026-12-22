//! Measures which speed each fan reaches at which duty, for the widget.
//!
//! ```text
//!  dbus: start, cancel, status ──▶ Board ◀── control loop: Run, one step per tick
//! ```
//!
//! It runs here and in memory only: the settings keep the user's mode all
//! the time, so when it ends in any way (done, cancelled, too hot, no
//! reading, crash, the widget gone) the fans go back to it. It ends by
//! itself after at most DUTIES × TICKS_MAX ticks, and earlier when nobody
//! asks for the status any more: a closed or crashed widget cannot cancel.

use crate::sensors::Thermal;
use crate::tool::{Fan, Tool};
use serde::Serialize;
use serde_json::{json, Value};
use std::sync::{Mutex, MutexGuard};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

pub const TICK: Duration = Duration::from_millis(500);

/// From fast to slow, so the laptop starts cool.
const DUTIES: [u32; 5] = [100, 80, 60, 40, 20];
/// A fan needs this long to follow a new duty; readings before do not count.
const TICKS_SETTLE: u32 = 6;
const TICKS_MAX: u32 = 20;
/// Readings that must agree, and how far apart they may be.
const WINDOW: usize = 5;
const STEADY_RPM: u32 = 60;
/// The widget asks every 500 ms.
const ABANDONED: Duration = Duration::from_secs(5);
/// Slow fans are no place to be with a laptop this hot.
const TOO_HOT_C: i32 = 90;

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum State {
    #[default]
    Idle,
    Running,
    Done,
    Failed,
}

#[derive(Debug, Clone, Default, Serialize)]
pub struct Status {
    pub state: State,
    /// Duty being measured.
    pub duty_pct: u32,
    pub progress_pct: u32,
    /// Why it failed.
    pub error: String,
}

/// What D-Bus and the control loop share.
#[derive(Default)]
pub struct Board {
    shared: Mutex<Shared>,
}

#[derive(Default)]
struct Shared {
    status: Status,
    /// When someone last asked for the status.
    asked: Option<Instant>,
}

impl Board {
    pub fn start(&self) -> Result<(), String> {
        let mut shared = self.lock();
        if shared.status.state == State::Running {
            return Err("a calibration is running".into());
        }
        shared.asked = Some(Instant::now());
        shared.status = Status {
            state: State::Running,
            duty_pct: DUTIES[0],
            ..Status::default()
        };
        Ok(())
    }

    pub fn cancel(&self) {
        let mut shared = self.lock();
        if shared.status.state == State::Running {
            shared.status = Status::default();
        }
    }

    /// For the widget: asking keeps the calibration going.
    pub fn status(&self) -> Status {
        let mut shared = self.lock();
        shared.asked = Some(Instant::now());
        shared.status.clone()
    }

    /// For the control loop; ends an abandoned one.
    pub fn running(&self) -> bool {
        let mut shared = self.lock();
        if shared.status.state != State::Running {
            return false;
        }
        if shared.asked.is_some_and(|at| at.elapsed() < ABANDONED) {
            return true;
        }
        shared.status = Status::failed("the widget was closed".into());
        false
    }

    /// Shows how it went or goes, unless it was cancelled meanwhile.
    pub fn report(&self, next: Status) {
        let mut shared = self.lock();
        if shared.status.state == State::Running {
            shared.status = next;
        }
    }

    fn lock(&self) -> MutexGuard<'_, Shared> {
        self.shared.lock().unwrap_or_else(|e| e.into_inner())
    }
}

impl Status {
    pub fn done() -> Status {
        Status {
            state: State::Done,
            ..Status::default()
        }
    }

    pub fn failed(error: String) -> Status {
        Status {
            state: State::Failed,
            error,
            ..Status::default()
        }
    }
}

/// `[duty %, rpm]` by duty, per fan.
type Table = Vec<Vec<[u32; 2]>>;

/// One calibration, stepped by the control loop.
#[derive(Default)]
pub struct Run {
    /// Index into DUTIES.
    stage: usize,
    /// Steps since the duty was set.
    ticks: u32,
    /// Last speeds of each fan.
    windows: Vec<Vec<u32>>,
    table: Table,
}

impl Run {
    /// `Some`: finished, with the table. An error ends it too.
    pub fn step(
        &mut self,
        tool: &Tool,
        thermal: &Result<Thermal, String>,
    ) -> Result<Option<Table>, String> {
        let thermal = thermal.as_ref().map_err(Clone::clone)?;
        self.check(thermal)?;

        if self.ticks == 0 {
            tool.set_fan_duty(Fan::All, DUTIES[self.stage])?;
        }
        self.ticks += 1;
        if self.ticks <= TICKS_SETTLE {
            return Ok(None);
        }

        for (window, fan) in self.windows.iter_mut().zip(&thermal.fans) {
            window.push(fan.rpm);
            if window.len() > WINDOW {
                window.remove(0);
            }
        }
        if !self.windows.iter().all(|w| steady(w)) && self.ticks < TICKS_MAX {
            return Ok(None);
        }

        for (points, window) in self.table.iter_mut().zip(&mut self.windows) {
            points.insert(0, [DUTIES[self.stage], median(window)]);
            window.clear();
        }
        if self.stage == 0 && self.table.iter().all(|points| points[0][1] == 0) {
            return Err(format!("no fan turns at {} %", DUTIES[0]));
        }
        self.ticks = 0;
        self.stage += 1;
        if self.stage < DUTIES.len() {
            return Ok(None);
        }
        for points in &mut self.table {
            points.insert(0, [0, 0]);
        }
        Ok(Some(std::mem::take(&mut self.table)))
    }

    pub fn status(&self) -> Status {
        let done = self.stage as u32 * TICKS_MAX + self.ticks;
        Status {
            state: State::Running,
            duty_pct: DUTIES[self.stage.min(DUTIES.len() - 1)],
            progress_pct: done * 100 / (DUTIES.len() as u32 * TICKS_MAX),
            error: String::new(),
        }
    }

    /// Whether it is safe and possible to go on.
    fn check(&mut self, thermal: &Thermal) -> Result<(), String> {
        let hottest = thermal
            .temps
            .values()
            .max()
            .ok_or("no sensor reports a temperature")?;
        if *hottest >= TOO_HOT_C {
            return Err(format!("the laptop is too hot ({hottest} °C)"));
        }

        let fans = thermal.fans.len();
        if fans == 0 {
            return Err("no fan reports its speed".into());
        }
        if self.table.is_empty() {
            self.table = vec![Vec::new(); fans];
            self.windows = vec![Vec::new(); fans];
        }
        if self.table.len() != fans {
            return Err("a fan stopped reporting its speed".into());
        }
        Ok(())
    }
}

/// As a patch for the settings. `points`: the first fan, as up to 1.4.
pub fn patch(table: &Table) -> Value {
    let now = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or_default();
    let fans: Vec<Value> = table
        .iter()
        .enumerate()
        .map(|(i, points)| json!({ "index": i, "points": points }))
        .collect();
    json!({ "fan": { "calibration": { "points": table.first(), "fans": fans, "updated_at": now } } })
}

fn steady(window: &[u32]) -> bool {
    let (min, max) = (window.iter().min(), window.iter().max());
    window.len() == WINDOW && max.zip(min).is_some_and(|(a, b)| a - b <= STEADY_RPM)
}

fn median(window: &[u32]) -> u32 {
    let mut sorted = window.to_vec();
    sorted.sort_unstable();
    sorted.get(sorted.len() / 2).copied().unwrap_or_default()
}
