//! A fixed duty gives way to the EC when the laptop gets hot.

use super::*;

const SENSOR: &str = "class/hwmon/hwmon11/temp2_input";
/// Longer than the service waits between two looks at the temperature.
const LOOK: Duration = Duration::from_secs(7);

fn manual(name: &str, duty: u32) -> Service {
    let s = Service::start(Setup {
        name,
        ..Setup::default()
    });
    s.set_config(json!({ "fan": { "mode": "manual", "manual": { "duty_pct": duty } } }))
        .unwrap();
    s.wait_until(|| s.called(&format!("--fansetduty {duty}")));
    s
}

fn count(s: &Service, call: &str) -> usize {
    s.calls().iter().filter(|c| *c == call).count()
}

#[test]
fn a_hot_laptop_gets_its_fans_back_until_it_is_cool() {
    let s = manual("heat", 0);
    assert_eq!(s.get("Thermal")["heat_guard"], false);
    let autos = count(&s, "--autofanctrl");

    s.sys(SENSOR, "90000");
    s.wait_until(|| count(&s, "--autofanctrl") > autos);
    s.wait_until(|| s.get("Thermal")["heat_guard"] == true);

    // Just below the limit it would go back and forth.
    s.sys(SENSOR, "85000");
    thread::sleep(LOOK);
    assert_eq!(count(&s, "--fansetduty 0"), 1, "not cool yet");

    s.sys(SENSOR, "79000");
    s.wait_until(|| count(&s, "--fansetduty 0") == 2);
    s.wait_until(|| s.get("Thermal")["heat_guard"] == false);
    assert_eq!(s.get("Config")["fan"]["manual"]["duty_pct"], 0);
}

#[test]
fn a_duty_set_while_hot_waits() {
    let s = Service::start(Setup {
        name: "heat-late",
        ..Setup::default()
    });
    s.sys(SENSOR, "95000");
    s.set_config(json!({ "fan": { "mode": "manual", "manual": { "duty_pct": 30 } } }))
        .unwrap();
    s.wait_until(|| s.get("Thermal")["heat_guard"] == true);
    assert!(!s.called("--fansetduty 30"));

    // Another mode is none of the guard's business.
    s.set_config(json!({ "fan": { "mode": "curve",
        "curve": { "points": [[40, 20], [80, 60]], "poll_ms": 200 } } }))
        .unwrap();
    s.wait_until(|| s.called("--fansetduty 90"));
    s.wait_until(|| s.get("Thermal")["heat_guard"] == false);
}

#[test]
fn full_duty_stays_when_hot() {
    // The EC could only slow the fans down.
    let s = manual("heat-full", 100);
    let autos = count(&s, "--autofanctrl");
    s.sys(SENSOR, "95000");
    thread::sleep(LOOK);
    assert_eq!(count(&s, "--autofanctrl"), autos);
    assert_eq!(s.get("Thermal")["heat_guard"], false);
}

#[test]
fn a_failed_hand_over_is_tried_again() {
    let s = manual("heat-retry", 20);
    fs::write(s.dir.join("fail-autofan"), "").unwrap();
    let autos = count(&s, "--autofanctrl");
    s.sys(SENSOR, "95000");
    s.wait_until(|| count(&s, "--autofanctrl") > autos + 2);
}

#[test]
fn guards_without_the_ec_driver_too() {
    let s = Service::start(Setup {
        name: "heat-tool",
        hwmon: Hwmon::None,
        ..Setup::default()
    });
    s.set_config(json!({ "telemetry": { "poll_ms": 60000 },
        "fan": { "mode": "manual", "manual": { "duty_pct": 20 } } }))
        .unwrap();
    s.wait_until(|| s.called("--fansetduty 20"));
    let autos = count(&s, "--autofanctrl");

    let tool = s.dir.join("framework_tool");
    let hot = FAKE_TOOL.replace("64 C", "96 C");
    fs::write(s.dir.join("hot"), hot).unwrap();
    fs::set_permissions(s.dir.join("hot"), fs::Permissions::from_mode(0o755)).unwrap();
    fs::rename(s.dir.join("hot"), &tool).unwrap();
    s.wait_until(|| count(&s, "--autofanctrl") > autos);
}

#[test]
fn full_duty_of_every_fan_stays_when_hot() {
    // The global 50 % drives no fan here.
    let s = Service::start(Setup {
        name: "heat-full-own",
        ..Setup::default()
    });
    s.set_config(
        json!({ "fan": { "mode": "manual", "manual": { "duty_pct": 50 },
        "overrides": [{ "index": 0, "manual": { "duty_pct": 100 } },
                      { "index": 1, "manual": { "duty_pct": 100 } }] } }),
    )
    .unwrap();
    s.wait_until(|| s.called("--fansetduty 0 100"));
    let autos = count(&s, "--autofanctrl");
    s.sys(SENSOR, "95000");
    thread::sleep(LOOK);
    assert_eq!(count(&s, "--autofanctrl"), autos);
    assert_eq!(s.get("Thermal")["heat_guard"], false);
}
