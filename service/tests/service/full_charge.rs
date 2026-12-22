//! "Charge full once": the user's limit comes back in every case.

use super::*;

/// A limit of 80 %, the battery at 77 % on the charger, charging to full.
fn charging_to_full(name: &str) -> Service {
    let s = Service::start(Setup {
        name,
        ..Setup::default()
    });
    s.set_config(
        json!({ "battery": { "charge_limit_max_pct": { "enabled": true, "value": 80 } } }),
    )
    .unwrap();
    s.wait_until(|| s.last_limit() == "80");
    s.call("StartFullCharge", &()).unwrap();
    s.wait_until(|| s.last_limit() == "100");
    assert_eq!(s.get("Power")["battery"]["full_charge"], true);
    s
}

#[test]
fn full_charge_ends_at_100_percent() {
    let s = charging_to_full("full-done");
    s.sys("class/power_supply/BAT1/capacity", "99");
    thread::sleep(Duration::from_millis(1500));
    assert_eq!(s.last_limit(), "100", "not full yet");

    s.sys("class/power_supply/BAT1/capacity", "100");
    s.wait_until(|| s.last_limit() == "80");
    assert_eq!(s.get("Power")["battery"]["full_charge"], false);

    // Below full again: no second full charge.
    s.sys("class/power_supply/BAT1/capacity", "95");
    thread::sleep(Duration::from_millis(1500));
    assert_eq!(s.last_limit(), "80");
}

#[test]
fn full_charge_ends_when_unplugged() {
    let s = charging_to_full("full-unplug");
    s.sys("class/power_supply/ACAD/online", "0");
    s.wait_until(|| s.last_limit() == "80");
    s.sys("class/power_supply/ACAD/online", "1");
    thread::sleep(Duration::from_millis(1500));
    assert_eq!(s.last_limit(), "80", "plugging in does not resume it");
}

#[test]
fn full_charge_can_be_cancelled() {
    let s = charging_to_full("full-cancel");
    s.call("CancelFullCharge", &()).unwrap();
    s.wait_until(|| s.last_limit() == "80");
}

#[test]
fn full_charge_does_not_survive_a_crash() {
    let mut s = charging_to_full("full-crash");
    let saved = fs::read_to_string(s.dir.join("state/config.json")).unwrap();
    let saved: Value = serde_json::from_str(&saved).unwrap();
    assert_eq!(saved["battery"]["charge_limit_max_pct"]["value"], 80);

    s.crash();
    s.restart();
    s.wait_until(|| s.last_limit() == "80");
    assert_eq!(s.get("Power")["battery"]["full_charge"], false);
}

#[test]
fn stopped_service_puts_the_limit_back() {
    // Stopped for good (or crashed too often): ExecStopPost is all that runs.
    let mut s = charging_to_full("full-stop");
    s.crash();
    // The EC may be busy just then; nobody else would try again.
    fs::write(s.dir.join("fail-autofan-once"), "").unwrap();
    fs::write(s.dir.join("fail-limit-once"), "").unwrap();
    let before = s.calls().len();
    let status = Command::new(env!("CARGO_BIN_EXE_framewidged"))
        .arg("--restore-fan")
        .arg("--framework-tool")
        .arg(s.dir.join("framework_tool"))
        .env("STATE_DIRECTORY", s.dir.join("state"))
        .status()
        .unwrap();
    assert!(status.success());
    assert_eq!(
        s.calls()[before..],
        [
            "--autofanctrl",
            "--autofanctrl",
            "--charge-limit 80",
            "--charge-limit 80"
        ],
        "each once more after the failure, the fans first"
    );
}

#[test]
fn full_charge_is_refused_where_it_makes_no_sense() {
    let s = Service::start(Setup {
        name: "full-refused",
        ..Setup::default()
    });
    let err = s.call("StartFullCharge", &()).unwrap_err();
    assert!(err.contains("no charge limit"), "{err}");

    s.set_config(
        json!({ "battery": { "charge_limit_max_pct": { "enabled": true, "value": 80 } } }),
    )
    .unwrap();
    s.sys("class/power_supply/ACAD/online", "0");
    let err = s.call("StartFullCharge", &()).unwrap_err();
    assert!(err.contains("charger"), "{err}");
    thread::sleep(Duration::from_millis(1500));
    assert!(!s.called("--charge-limit 100"));
}

#[test]
fn limit_is_retried_although_the_fans_fail() {
    let mut s = charging_to_full("full-stop-nofan");
    s.crash();
    fs::write(s.dir.join("fail-autofan"), "").unwrap();
    fs::write(s.dir.join("fail-limit-once"), "").unwrap();
    let before = s.calls().len();
    let status = Command::new(env!("CARGO_BIN_EXE_framewidged"))
        .arg("--restore-fan")
        .arg("--framework-tool")
        .arg(s.dir.join("framework_tool"))
        .env("STATE_DIRECTORY", s.dir.join("state"))
        .status()
        .unwrap();
    assert!(!status.success(), "the fans were not handed back");
    let limits = s.calls()[before..]
        .iter()
        .filter(|c| *c == "--charge-limit 80")
        .count();
    assert_eq!(limits, 2);
}

#[test]
fn restore_fan_without_the_tool_does_not_wait() {
    // Each stop and restart of the service would take that long.
    let start = Instant::now();
    let status = Command::new(env!("CARGO_BIN_EXE_framewidged"))
        .args(["--restore-fan", "--framework-tool", "/missing"])
        .status()
        .unwrap();
    assert!(!status.success());
    assert!(
        start.elapsed() < Duration::from_secs(1),
        "{:?}",
        start.elapsed()
    );
}
