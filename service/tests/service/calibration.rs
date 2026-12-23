//! Measuring the fans: whatever ends it, they go back to the user's mode.

use super::*;

/// A calibration that has set its first duty. The fake fan always turns at 2200 RPM.
fn calibrating(name: &str) -> Service {
    let s = Service::start(Setup {
        name,
        ..Setup::default()
    });
    s.wait_until(|| s.called("--autofanctrl"));
    s.call("StartCalibration", &()).unwrap();
    s.wait_until(|| s.last_fan() == "--fansetduty 100");
    assert_eq!(s.get("Calibration")["state"], "running");
    assert_eq!(s.get("Config")["fan"]["mode"], "disabled", "only in memory");
    s
}

impl Service {
    /// The last fan command to the EC.
    fn last_fan(&self) -> String {
        let fan = |c: &&String| c.starts_with("--fansetduty") || *c == "--autofanctrl";
        self.calls().iter().rfind(fan).cloned().unwrap_or_default()
    }
}

#[test]
fn calibration_measures_and_hands_the_fans_back() {
    let s = calibrating("calib-done");
    assert!(s.call("StartCalibration", &()).is_err(), "one at a time");
    let deadline = Instant::now() + Duration::from_secs(50);
    while s.get("Calibration")["state"] == "running" {
        assert!(Instant::now() < deadline, "does not end by itself");
        thread::sleep(Duration::from_millis(200));
    }

    assert_eq!(s.get("Calibration")["state"], "done");
    s.wait_until(|| s.last_fan() == "--autofanctrl");
    for duty in [100, 80, 60, 40, 20] {
        assert!(s.called(&format!("--fansetduty {duty}")), "{duty} %");
    }
    let table = json!([
        [0, 0],
        [20, 2200],
        [40, 2200],
        [60, 2200],
        [80, 2200],
        [100, 2200]
    ]);
    let fan = &s.get("Config")["fan"];
    assert_eq!(fan["calibration"]["points"], table);
    assert_eq!(
        fan["calibration"]["fans"],
        json!([{ "index": 0, "points": table }])
    );
    assert_eq!(fan["mode"], "disabled");
}

#[test]
fn cancelled_calibration_hands_the_fans_back() {
    let s = calibrating("calib-cancel");
    s.call("CancelCalibration", &()).unwrap();
    s.wait_until(|| s.last_fan() == "--autofanctrl");
    assert_eq!(s.get("Calibration")["state"], "idle");
    assert_eq!(s.get("Config")["fan"]["calibration"], Value::Null);
}

#[test]
fn cancelled_calibration_restores_a_manual_duty() {
    let s = Service::start(Setup {
        name: "calib-manual",
        ..Setup::default()
    });
    s.set_config(json!({ "fan": { "mode": "manual", "manual": { "duty_pct": 35 } } }))
        .unwrap();
    s.wait_until(|| s.last_fan() == "--fansetduty 35");
    s.call("StartCalibration", &()).unwrap();
    s.wait_until(|| s.last_fan() == "--fansetduty 100");
    s.call("CancelCalibration", &()).unwrap();
    s.wait_until(|| s.last_fan() == "--fansetduty 35");
}

/// Waits for the failure and the fans going back; returns the reason.
fn failure(s: &Service) -> String {
    s.wait_until(|| s.get("Calibration")["state"] == "failed");
    s.wait_until(|| s.last_fan() == "--autofanctrl");
    s.get("Calibration")["error"].as_str().unwrap().to_string()
}

#[test]
fn heat_ends_a_calibration() {
    let s = calibrating("calib-hot");
    s.sys("class/hwmon/hwmon11/temp2_input", "90000");
    assert!(failure(&s).contains("too hot"));
}

#[test]
fn lost_temperatures_end_a_calibration() {
    let s = calibrating("calib-blind");
    s.sys("class/hwmon/hwmon11/temp1_fault", "1");
    s.sys("class/hwmon/hwmon11/temp2_fault", "1");
    assert!(failure(&s).contains("temperature"));
}

#[test]
fn refused_duty_ends_a_calibration() {
    let s = Service::start(Setup {
        name: "calib-refused",
        faults: &["fail-duty"],
        ..Setup::default()
    });
    s.call("StartCalibration", &()).unwrap();
    assert!(failure(&s).contains("--fansetduty"));
}

#[test]
fn crash_during_a_calibration_hands_the_fans_back() {
    let mut s = calibrating("calib-crash");
    s.crash();
    let status = Command::new(env!("CARGO_BIN_EXE_framewidged"))
        .arg("--restore-fan")
        .arg("--framework-tool")
        .arg(s.dir.join("framework_tool"))
        .status()
        .unwrap();
    assert!(status.success());
    assert_eq!(s.last_fan(), "--autofanctrl");

    s.restart();
    assert_eq!(s.get("Calibration")["state"], "idle", "it does not resume");
    thread::sleep(Duration::from_millis(1200));
    assert_eq!(s.last_fan(), "--autofanctrl");
}

#[test]
fn abandoned_calibration_hands_the_fans_back() {
    // The widget crashed or its popup went away: nobody asks any more.
    let s = calibrating("calib-gone");
    thread::sleep(Duration::from_secs(4));
    assert_ne!(s.last_fan(), "--autofanctrl", "not at once");
    s.wait_until(|| s.last_fan() == "--autofanctrl");
    assert!(failure(&s).contains("closed"));
}

#[test]
fn fans_that_stand_still_are_not_measured() {
    let s = calibrating("calib-still");
    s.sys("class/hwmon/hwmon11/fan1_input", "0");
    assert!(failure(&s).contains("no fan turns"));
}
