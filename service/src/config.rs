//! Persistent settings, in the schema the widget reads and writes over
//! D-Bus (`Config`, `SetConfig`). A write is a partial patch: objects merge
//! key by key, everything else (arrays, numbers, null) replaces.
//!
//! On first start the settings of framework-control are taken over, so a
//! switch from that service keeps the fan curve and limits.

use crate::sensors;
use serde::{Deserialize, Serialize};
use serde_json::Value;
use std::fs;
use std::path::{Path, PathBuf};

const CONFIG_FILE: &str = "config.json";

/// framework-control's settings, imported once.
pub const LEGACY_CONFIG: &str = "/etc/framework-control/config.json";

pub const PCT_MAX: u32 = 100;
pub const CHARGE_LIMIT_MIN: u8 = 25;
pub const CHARGE_LIMIT_MAX: u8 = 100;
/// Lowest poll interval the widget offers; 0 would spin the fan loop.
const POLL_MS_MIN: u64 = 100;

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Config {
    pub fan: FanConfig,
    pub battery: BatteryConfig,
    pub telemetry: TelemetryConfig,
    pub profiles: Vec<Profile>,
}

#[derive(Debug, Clone, Copy, Default, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum FanMode {
    /// The EC runs its own curve.
    #[default]
    Disabled,
    Manual,
    Curve,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct FanConfig {
    pub mode: FanMode,
    pub manual: Option<Manual>,
    pub curve: Option<Curve>,
    /// Per-fan settings (Framework 16 has two fans); a fan without one follows the global setting.
    pub overrides: Vec<Override>,
    /// Duty -> RPM tables measured by calibration.rs; for the widget, no rule reads them.
    pub calibration: Option<Value>,
    /// Named curves; one may switch on by itself when the power source changes.
    pub presets: Vec<Preset>,
}

impl FanConfig {
    /// The manual duty of one fan: its own, else the global one.
    pub fn manual_duty(&self, index: u32) -> Option<u32> {
        let own = self.overrides.iter().find(|o| o.index == index);
        own.and_then(|o| o.manual.as_ref())
            .or(self.manual.as_ref())
            .map(|m| m.duty_pct.min(PCT_MAX))
    }
}

impl Default for FanConfig {
    fn default() -> Self {
        FanConfig {
            mode: FanMode::Disabled,
            manual: Some(Manual { duty_pct: 50 }),
            curve: Some(Curve::default()),
            overrides: Vec::new(),
            calibration: None,
            presets: Vec::new(),
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Manual {
    pub duty_pct: u32,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct Curve {
    /// Hottest of these sensors drives the curve; none or unknown names: hottest of all.
    pub sensors: Vec<String>,
    /// [temperature °C, duty %]; [0,0] and [100,100] are implied.
    pub points: Vec<[u32; 2]>,
    /// A falling temperature lowers the duty only after dropping this far.
    pub hysteresis_c: u32,
    pub rate_limit_pct_per_step: u32,
    /// Spin-down step; unset: same as spin-up.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub rate_limit_down_pct_per_step: Option<u32>,
    pub poll_ms: u64,
}

impl Default for Curve {
    fn default() -> Self {
        Curve {
            sensors: Vec::new(),
            points: vec![[40, 0], [60, 40], [75, 80], [85, 100]],
            hysteresis_c: 2,
            rate_limit_pct_per_step: 100,
            rate_limit_down_pct_per_step: None,
            poll_ms: 2000,
        }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Override {
    pub index: u32,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub manual: Option<Manual>,
    #[serde(default, skip_serializing_if = "Option::is_none")]
    pub curve: Option<Curve>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Preset {
    pub name: String,
    pub curve: Curve,
    /// Plasma Activity that applies it; the widget switches, this service only stores it.
    #[serde(default)]
    pub activity_id: String,
    /// Applied by this service when the laptop switches to this power source.
    #[serde(default)]
    pub power_source: Option<PowerSource>,
}

/// Fans, power profile and charge limit under one name. The service only keeps
/// it; the widget applies it through SetConfig and SetPowerProfile.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct Profile {
    pub name: String,
    #[serde(default)]
    pub fan: ProfileFan,
    /// One of power-profiles-daemon's; none: leaves it as it is.
    #[serde(default)]
    pub power_profile: Option<String>,
    #[serde(default)]
    pub charge_limit_max_pct: Option<Setting<u8>>,
}

/// The part of FanConfig a profile sets.
#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct ProfileFan {
    pub mode: FanMode,
    pub manual: Option<Manual>,
    pub curve: Option<Curve>,
    pub overrides: Vec<Override>,
}

#[derive(Debug, Clone, Copy, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum PowerSource {
    Ac,
    Battery,
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
pub struct Setting<T> {
    pub enabled: bool,
    pub value: T,
}

impl<T> Setting<T> {
    pub fn active(&self) -> Option<&T> {
        self.enabled.then_some(&self.value)
    }
}

#[derive(Debug, Clone, Default, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct BatteryConfig {
    pub charge_limit_max_pct: Option<Setting<u8>>,
    pub charge_rate_c: Option<Setting<f32>>,
    pub charge_rate_soc_threshold_pct: Option<u8>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
#[serde(default)]
pub struct TelemetryConfig {
    pub poll_ms: u64,
    pub retain_seconds: u64,
}

impl Default for TelemetryConfig {
    fn default() -> Self {
        TelemetryConfig {
            poll_ms: 2000,
            retain_seconds: 1800,
        }
    }
}

impl Config {
    /// Applies a partial patch; the result must still be a valid config.
    pub fn patched(&self, patch: &Value) -> Result<Config, String> {
        if !patch.is_object() {
            return Err("patch must be a JSON object".into());
        }

        let mut merged = serde_json::to_value(self).map_err(|e| e.to_string())?;
        merge(&mut merged, patch);
        let mut cfg: Config = serde_json::from_value(merged).map_err(|e| e.to_string())?;
        cfg.normalize();
        cfg.validate()?;
        Ok(cfg)
    }

    /// The config with the preset for `source` as the active curve, if there is one.
    pub fn with_preset_for(&self, source: PowerSource) -> Option<Config> {
        let preset = self
            .fan
            .presets
            .iter()
            .find(|p| p.power_source == Some(source))?;
        let mut cfg = self.clone();
        cfg.fan.mode = FanMode::Curve;
        cfg.fan.curve = Some(preset.curve.clone());
        Some(cfg)
    }

    /// Sensor names as the sensors module reports them (see sensors::canonical).
    fn normalize(&mut self) {
        let fan = &mut self.fan;
        let curves = fan
            .curve
            .iter_mut()
            .chain(fan.overrides.iter_mut().filter_map(|o| o.curve.as_mut()))
            .chain(fan.presets.iter_mut().map(|p| &mut p.curve))
            .chain(self.profiles.iter_mut().flat_map(|p| {
                let own = p.fan.overrides.iter_mut();
                p.fan
                    .curve
                    .iter_mut()
                    .chain(own.filter_map(|o| o.curve.as_mut()))
            }));
        for curve in curves {
            for name in &mut curve.sensors {
                *name = sensors::canonical(name);
            }
        }
    }

    fn validate(&self) -> Result<(), String> {
        let fan = &self.fan;
        let curves = fan
            .curve
            .iter()
            .chain(fan.overrides.iter().filter_map(|o| o.curve.as_ref()))
            .chain(fan.presets.iter().map(|p| &p.curve));
        check_curves(curves)?;
        check_duties(&fan.manual, &fan.overrides)?;

        for (i, preset) in fan.presets.iter().enumerate() {
            if preset.name.trim().is_empty() {
                return Err("preset name must not be empty".into());
            }
            let later = &fan.presets[i + 1..];
            if later.iter().any(|p| p.name == preset.name) {
                return Err(format!("two presets named {}", preset.name));
            }
            if preset.power_source.is_some()
                && later.iter().any(|p| p.power_source == preset.power_source)
            {
                return Err("one preset per power source".into());
            }
        }

        check_charge_limit(&self.battery.charge_limit_max_pct)?;
        self.validate_profiles()?;

        if self
            .battery
            .charge_rate_soc_threshold_pct
            .is_some_and(|soc| u32::from(soc) > PCT_MAX)
        {
            return Err("charge rate SoC threshold must be within 0..100".into());
        }

        Ok(())
    }

    /// A profile must hold nothing the same settings would be refused for.
    fn validate_profiles(&self) -> Result<(), String> {
        for (i, profile) in self.profiles.iter().enumerate() {
            if profile.name.trim().is_empty() {
                return Err("profile name must not be empty".into());
            }
            if self.profiles[i + 1..]
                .iter()
                .any(|p| p.name == profile.name)
            {
                return Err(format!("two profiles named {}", profile.name));
            }

            let fan = &profile.fan;
            let own = fan.overrides.iter().filter_map(|o| o.curve.as_ref());
            check_curves(fan.curve.iter().chain(own))?;
            check_duties(&fan.manual, &fan.overrides)?;
            check_charge_limit(&profile.charge_limit_max_pct)?;
        }
        Ok(())
    }
}

fn check_curves<'a>(curves: impl Iterator<Item = &'a Curve>) -> Result<(), String> {
    for curve in curves {
        if curve
            .points
            .iter()
            .any(|[t, d]| *t > PCT_MAX || *d > PCT_MAX)
        {
            return Err("curve points must be within 0..100".into());
        }
        if curve.rate_limit_pct_per_step == 0 || curve.rate_limit_down_pct_per_step == Some(0) {
            return Err("rate limit must be at least 1".into());
        }
        if curve.poll_ms < POLL_MS_MIN {
            return Err(format!("curve poll_ms must be at least {POLL_MS_MIN}"));
        }
    }
    Ok(())
}

fn check_duties(all: &Option<Manual>, overrides: &[Override]) -> Result<(), String> {
    let mut manuals = all
        .iter()
        .chain(overrides.iter().filter_map(|o| o.manual.as_ref()));
    if manuals.any(|m| m.duty_pct > PCT_MAX) {
        return Err("duty must be within 0..100".into());
    }
    Ok(())
}

fn check_charge_limit(limit: &Option<Setting<u8>>) -> Result<(), String> {
    let Some(pct) = limit.as_ref().and_then(Setting::active) else {
        return Ok(());
    };
    if !(CHARGE_LIMIT_MIN..=CHARGE_LIMIT_MAX).contains(pct) {
        return Err(format!(
            "charge limit must be within {CHARGE_LIMIT_MIN}..{CHARGE_LIMIT_MAX}"
        ));
    }
    Ok(())
}

fn merge(dst: &mut Value, patch: &Value) {
    let (Value::Object(dst), Value::Object(patch)) = (&mut *dst, patch) else {
        *dst = patch.clone();
        return;
    };
    for (key, value) in patch {
        match dst.get_mut(key) {
            Some(slot) if slot.is_object() && value.is_object() => merge(slot, value),
            _ => {
                dst.insert(key.clone(), value.clone());
            }
        }
    }
}

/// The settings file in the state directory.
pub struct Store {
    path: PathBuf,
}

impl Store {
    pub fn new(state_dir: &Path) -> Store {
        Store {
            path: state_dir.join(CONFIG_FILE),
        }
    }

    /// Own file, else framework-control's (imported), else defaults.
    pub fn load(&self, legacy: &Path) -> Config {
        if let Some(cfg) = self.saved() {
            return cfg;
        }

        let Ok(text) = fs::read_to_string(legacy) else {
            return Config::default();
        };
        let cfg = serde_json::from_str::<Value>(&text)
            .map(|v| import(&v))
            .unwrap_or_default();
        eprintln!("<5>imported settings from {}", legacy.display());
        if let Err(e) = self.save(&cfg) {
            eprintln!("<4>{e}");
        }
        cfg
    }

    /// Own file, defaults if it cannot be parsed; `None` before the first save.
    pub fn saved(&self) -> Option<Config> {
        let text = fs::read_to_string(&self.path).ok()?;
        Some(match serde_json::from_str::<Config>(&text) {
            Ok(mut cfg) => {
                cfg.normalize();
                cfg
            }
            Err(e) => {
                eprintln!("<4>{}: {e}; using defaults", self.path.display());
                Config::default()
            }
        })
    }

    /// Atomic: a crash mid-write leaves the old file.
    pub fn save(&self, cfg: &Config) -> Result<(), String> {
        let text = serde_json::to_string_pretty(cfg).map_err(|e| e.to_string())?;
        let tmp = self.path.with_extension("json.tmp");
        if let Some(dir) = self.path.parent() {
            fs::create_dir_all(dir).map_err(|e| format!("{}: {e}", dir.display()))?;
        }
        fs::write(&tmp, text).map_err(|e| format!("{}: {e}", tmp.display()))?;
        fs::rename(&tmp, &self.path).map_err(|e| format!("{}: {e}", self.path.display()))
    }
}

/// framework-control config, before (flat `fan`) or since 0.5.5 (`fan.profiles`).
fn import(legacy: &Value) -> Config {
    let mut v = legacy.clone();

    if let Some(fan) = v.get_mut("fan").and_then(Value::as_object_mut) {
        let active = fan
            .get("active_profile")
            .and_then(Value::as_str)
            .unwrap_or("default")
            .to_string();
        let profile = fan
            .get("profiles")
            .and_then(Value::as_array)
            .and_then(|ps| ps.iter().find(|p| p["id"] == active.as_str()).cloned());
        if let Some(Value::Object(profile)) = profile {
            for key in ["mode", "manual", "curve", "overrides"] {
                if let Some(value) = profile.get(key) {
                    fan.insert(key.into(), value.clone());
                }
            }
        }

        // 0.5.5 calibrates per fan; the widget keeps one table.
        let first_fan = fan
            .get("calibration")
            .and_then(|c| c["fans"][0]["points"].as_array())
            .cloned();
        if let Some(points) = first_fan {
            let updated_at = fan["calibration"]["updated_at"].clone();
            fan.insert(
                "calibration".into(),
                serde_json::json!({ "points": points, "updated_at": updated_at }),
            );
        }
    }

    // Fields this service does not know are dropped, invalid sections reset.
    let defaults = serde_json::to_value(Config::default()).unwrap_or_default();
    let mut cfg = Config::default();
    for section in ["fan", "battery", "telemetry"] {
        let mut merged = defaults.clone();
        merge(
            &mut merged,
            &serde_json::json!({ section: v[section].clone() }),
        );
        match serde_json::from_value::<Config>(merged) {
            Ok(c) if c.validate().is_ok() => match section {
                "fan" => cfg.fan = c.fan,
                "battery" => cfg.battery = c.battery,
                _ => cfg.telemetry = c.telemetry,
            },
            _ => eprintln!("<4>framework-control {section} settings not imported"),
        }
    }
    cfg.normalize();
    cfg
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    /// The widget's tests run against this file; it must be what the service really sends.
    #[test]
    fn default_config_matches_the_fixture() {
        let fixture: Value =
            serde_json::from_str(include_str!("../../tests/fixtures/default_config.json")).unwrap();
        assert_eq!(serde_json::to_value(Config::default()).unwrap(), fixture);
    }

    #[test]
    fn patch_merges_objects_and_replaces_arrays() {
        let cfg = Config::default()
            .patched(&json!({ "fan": { "mode": "curve", "curve": { "points": [[50, 50]] } } }))
            .unwrap();
        assert_eq!(cfg.fan.mode, FanMode::Curve);
        let curve = cfg.fan.curve.unwrap();
        assert_eq!(curve.points, vec![[50, 50]]);
        assert_eq!(curve.hysteresis_c, 2, "untouched keys stay");
    }

    #[test]
    fn patch_renames_old_sensor_names() {
        let cfg = Config::default()
            .patched(&json!({ "fan": { "curve": { "sensors": ["APU", "F75303_CPU"] } } }))
            .unwrap();
        assert_eq!(
            cfg.fan.curve.unwrap().sensors,
            vec!["cpu@4c", "cpu_f75303@4d"]
        );
    }

    fn preset(name: &str, source: Option<&str>) -> Value {
        json!({ "name": name, "curve": { "points": [[50, 60]] }, "power_source": source })
    }

    #[test]
    fn preset_for_power_source_becomes_the_curve() {
        let cfg = Config::default()
            .patched(&json!({ "fan": { "presets": [preset("Quiet", Some("battery")), preset("Fast", None)] } }))
            .unwrap();
        let on_battery = cfg.with_preset_for(PowerSource::Battery).unwrap();
        assert_eq!(on_battery.fan.mode, FanMode::Curve);
        assert_eq!(on_battery.fan.curve.unwrap().points, vec![[50, 60]]);
        assert!(cfg.with_preset_for(PowerSource::Ac).is_none());
    }

    #[test]
    fn presets_must_be_unique() {
        let base = Config::default();
        let same_name = json!({ "fan": { "presets": [preset("A", None), preset("A", None)] } });
        let same_source =
            json!({ "fan": { "presets": [preset("A", Some("ac")), preset("B", Some("ac"))] } });
        assert!(base.patched(&same_name).is_err());
        assert!(base.patched(&same_source).is_err());
        assert!(base
            .patched(&json!({ "fan": { "presets": [preset(" ", None)] } }))
            .is_err());
    }

    fn profile(name: &str, curve: Value, limit: u8) -> Value {
        json!({ "name": name, "power_profile": "power-saver",
                "fan": { "mode": "curve", "manual": { "duty_pct": 40 }, "curve": curve },
                "charge_limit_max_pct": { "enabled": true, "value": limit } })
    }

    #[test]
    fn profiles_are_kept_as_sent() {
        let curve = json!({ "points": [[50, 60]], "sensors": ["APU"] });
        let cfg = Config::default()
            .patched(&json!({ "profiles": [profile("Quiet", curve, 80)] }))
            .unwrap();
        assert_eq!(cfg.fan, FanConfig::default(), "saving applies nothing");

        let kept = &cfg.profiles[0];
        assert_eq!(kept.power_profile.as_deref(), Some("power-saver"));
        let curve = kept.fan.curve.as_ref().unwrap();
        assert_eq!(curve.points, vec![[50, 60]]);
        assert_eq!(curve.sensors, vec!["cpu@4c"], "old sensor name renamed");
    }

    /// The file of a version before profiles: nothing in it may be lost.
    #[test]
    fn settings_without_profiles_load() {
        let mut old = serde_json::to_value(Config::default()).unwrap();
        old.as_object_mut().unwrap().remove("profiles").unwrap();
        old["fan"]["mode"] = json!("curve");
        old["battery"]["charge_limit_max_pct"] = json!({ "enabled": true, "value": 80 });

        let cfg: Config = serde_json::from_value(old).unwrap();
        assert!(cfg.profiles.is_empty());
        assert_eq!(cfg.fan.mode, FanMode::Curve);
        assert_eq!(
            cfg.battery.charge_limit_max_pct.unwrap().active(),
            Some(&80)
        );
    }

    #[test]
    fn profiles_must_be_valid() {
        let good = json!({ "points": [[50, 60]] });
        let refused = |profiles: Value| {
            Config::default()
                .patched(&json!({ "profiles": profiles }))
                .is_err()
        };
        assert!(refused(json!([
            profile("A", good.clone(), 80),
            profile("A", good.clone(), 80)
        ])));
        assert!(refused(json!([profile(" ", good.clone(), 80)])));
        assert!(refused(json!([profile("A", good.clone(), 10)])));
        assert!(refused(json!([profile(
            "A",
            json!({ "points": [[50, 160]] }),
            80
        )])));

        let mut fast = profile("A", good, 80);
        fast["fan"]["manual"]["duty_pct"] = json!(120);
        assert!(refused(json!([fast])));
    }

    #[test]
    fn patch_rejects_invalid_values() {
        let base = Config::default();
        assert!(base
            .patched(&json!({ "fan": { "mode": "turbo" } }))
            .is_err());
        assert!(base
            .patched(&json!({ "fan": { "manual": { "duty_pct": 120 } } }))
            .is_err());
        assert!(base
            .patched(
                &json!({ "battery": { "charge_limit_max_pct": { "enabled": true, "value": 10 } } })
            )
            .is_err());
        assert!(base.patched(&json!([1])).is_err());
        let soc = json!({ "battery": { "charge_rate_soc_threshold_pct": 200,
                                       "charge_rate_c": { "enabled": true, "value": 0.5 } } });
        assert!(base.patched(&soc).is_err(), "SoC threshold beyond 100 %");
    }

    #[test]
    fn patch_ignores_unknown_keys() {
        let cfg = Config::default()
            .patched(&json!({ "ui": { "theme": "x" } }))
            .unwrap();
        assert_eq!(cfg, Config::default());
    }

    #[test]
    fn import_framework_control_0_5_5_profiles() {
        let legacy = json!({
            "fan": {
                "active_profile": "quiet",
                "calibration": { "fans": [{ "index": 0, "points": [[0, 0], [100, 8260]] }], "updated_at": 7 },
                "profiles": [
                    { "id": "default", "mode": "disabled" },
                    { "id": "quiet", "mode": "curve", "manual": { "duty_pct": 100 },
                      "curve": { "points": [[0, 16], [83, 100]], "hysteresis_c": 2, "poll_ms": 2000,
                                 "rate_limit_pct_per_step": 100, "sensors": ["APU"] }, "overrides": [] }
                ]
            },
            "battery": { "charge_limit_max_pct": { "enabled": true, "value": 90 }, "charge_rate_c": null },
            "power": { "ac": null, "battery": { "governor": { "enabled": false, "value": "" } } },
            "telemetry": { "poll_ms": 1000 },
            "ui": { "theme": null },
            "version": 1
        });
        let cfg = import(&legacy);
        assert_eq!(cfg.fan.mode, FanMode::Curve);
        assert_eq!(cfg.fan.curve.as_ref().unwrap().sensors, vec!["cpu@4c"]);
        assert_eq!(
            cfg.fan.calibration.as_ref().unwrap()["points"],
            json!([[0, 0], [100, 8260]])
        );
        assert_eq!(cfg.battery.charge_limit_max_pct.unwrap().value, 90);
        assert_eq!(cfg.telemetry.poll_ms, 1000);
        assert_eq!(cfg.telemetry.retain_seconds, 1800);
    }

    #[test]
    fn import_flat_fan_settings_and_skip_broken_sections() {
        let legacy = json!({
            "fan": { "mode": "manual", "manual": { "duty_pct": 42 } },
            "battery": { "charge_limit_max_pct": { "enabled": true, "value": "lots" } }
        });
        let cfg = import(&legacy);
        assert_eq!(cfg.fan.mode, FanMode::Manual);
        assert_eq!(cfg.fan.manual.unwrap().duty_pct, 42);
        assert_eq!(cfg.battery, BatteryConfig::default());
    }

    #[test]
    fn store_round_trip_and_first_start_import() {
        let dir = std::env::temp_dir().join(format!("framewidged-store-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let legacy = dir.join("legacy.json");
        fs::create_dir_all(&dir).unwrap();
        fs::write(
            &legacy,
            r#"{"fan":{"mode":"manual","manual":{"duty_pct":30}}}"#,
        )
        .unwrap();

        let store = Store::new(&dir.join("state"));
        assert_eq!(store.load(&legacy).fan.mode, FanMode::Manual);

        // The import was saved; the legacy file is not read again.
        fs::write(&legacy, r#"{"fan":{"mode":"curve"}}"#).unwrap();
        assert_eq!(store.load(&legacy).fan.mode, FanMode::Manual);
    }
}
