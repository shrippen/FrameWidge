//! Heat guard of the manual mode: a fixed duty does not follow the
//! temperature, so a hot laptop gets its fans back until it has cooled.
//!
//! ```text
//!  °C  90 ──┐ hot: the EC controls the fans
//!           │
//!      80 ──┴─ cool: the user's duty again
//! ```

use crate::config::{FanConfig, FanMode, PCT_MAX};
use crate::sensors::{self, Thermal};
use std::time::{Duration, Instant};

const HOT_C: i32 = 90;
/// Well below HOT_C, or the fans would go back and forth.
const COOL_C: i32 = 80;
/// Without the EC hwmon driver a look is a framework_tool call.
const LOOK_EVERY: Duration = Duration::from_secs(5);

#[derive(Default)]
pub struct Guard {
    hot: bool,
    looked: Option<Instant>,
}

impl Guard {
    /// Whether the next step should bring a temperature.
    pub fn due(&self, fan: &FanConfig, fans: Option<usize>) -> bool {
        applies(fan, fans) && self.looked.is_none_or(|at| at.elapsed() >= LOOK_EVERY)
    }

    /// Takes a reading, if there is one, and says whether the laptop is too
    /// hot for its fixed duty. Without a reading the last answer holds.
    pub fn check(&mut self, fan: &FanConfig, fans: Option<usize>, thermal: &Thermal) -> bool {
        if !applies(fan, fans) {
            *self = Guard::default();
            return false;
        }
        if self.due(fan, fans) {
            self.looked = Some(Instant::now());
        }

        let Some(temp) = sensors::hottest(&thermal.temps, &[]) else {
            return self.hot;
        };
        let hot = temp >= if self.hot { COOL_C } else { HOT_C };
        if hot != self.hot {
            let who = if hot { "the EC" } else { "the set duty" };
            eprintln!("<5>fan: {temp} °C; {who} takes over");
        }
        self.hot = hot;
        hot
    }

    pub fn hot(&self) -> bool {
        self.hot
    }
}

/// A fixed duty the EC could raise. At full duty it could only slow down.
/// `fans`: how many there are, None while not known; then one is looked at.
fn applies(fan: &FanConfig, fans: Option<usize>) -> bool {
    let count = fans.unwrap_or(1) as u32;
    fan.mode == FanMode::Manual
        && (0..count).any(|i| fan.manual_duty(i).is_some_and(|d| d < PCT_MAX))
}
