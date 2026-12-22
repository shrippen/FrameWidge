//! Settings per fan (Framework 16): a fan nothing sets belongs to the EC.

use super::*;

/// Two fans, both on a curve that asks for 51 %.
fn two_fans(name: &str) -> Service {
    let s = Service::start(Setup {
        name,
        ..Setup::default()
    });
    s.sys("class/hwmon/hwmon11/fan2_input", "2300");
    s.set_config(json!({ "fan": { "mode": "curve",
        "curve": { "points": [[40, 20], [80, 60]], "poll_ms": 200 } } }))
        .unwrap();
    s.wait_until(|| s.called("--fansetduty 51"));
    s
}

/// The fan commands since `before`, once there are some.
fn since(s: &Service, before: usize) -> Vec<String> {
    s.wait_until(|| s.calls().len() > before);
    thread::sleep(Duration::from_millis(2500));
    s.calls()[before..]
        .iter()
        .filter(|c| c.starts_with("--fansetduty") || *c == "--autofanctrl")
        .cloned()
        .collect()
}

#[test]
fn each_fan_gets_its_own_duty() {
    let s = two_fans("perfan-duty");
    let before = s.calls().len();
    s.set_config(
        json!({ "fan": { "mode": "manual", "manual": { "duty_pct": 30 },
        "overrides": [{ "index": 1, "manual": { "duty_pct": 70 } }] } }),
    )
    .unwrap();
    assert_eq!(
        since(&s, before),
        ["--autofanctrl", "--fansetduty 0 30", "--fansetduty 1 70"]
    );
}

#[test]
fn a_fan_without_a_duty_goes_to_the_ec() {
    // Fan 0 has no duty of its own and there is none for all: it must not
    // stay at what the curve set last.
    let s = two_fans("perfan-none");
    let before = s.calls().len();
    s.set_config(json!({ "fan": { "mode": "manual", "manual": null,
        "overrides": [{ "index": 1, "manual": { "duty_pct": 70 } }] } }))
        .unwrap();
    assert_eq!(since(&s, before), ["--autofanctrl", "--fansetduty 1 70"]);

    // Nor when its own duty is taken away.
    let before = s.calls().len();
    s.set_config(json!({ "fan": { "overrides": [{ "index": 0, "manual": { "duty_pct": 60 } }] } }))
        .unwrap();
    assert_eq!(since(&s, before), ["--autofanctrl", "--fansetduty 0 60"]);
}

#[test]
fn a_missing_curve_leaves_the_fans_to_the_ec() {
    let s = two_fans("perfan-nocurve");
    s.set_config(json!({ "fan": { "mode": "manual", "manual": { "duty_pct": 30 } } }))
        .unwrap();
    s.wait_until(|| s.called("--fansetduty 30"));
    let before = s.calls().len();
    s.set_config(json!({ "fan": { "mode": "curve", "curve": null } }))
        .unwrap();
    assert_eq!(since(&s, before), ["--autofanctrl"]);
}
