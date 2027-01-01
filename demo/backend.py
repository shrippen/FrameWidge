#!/usr/bin/env python3
"""Demo stand-in for framewidged (the FrameWidge service): tests/fixtures/mock_backend.py with the
laptop of the shrippen demo world (Studio Weber's editing laptop rendering a rough cut, see
demo/world.json).

Temperatures and fan follow a render job that ramps up and down, the history covers the last
half hour, the fan runs on a curve, the battery stops at the charge limit and the power profile is
the world's.

  demo/backend.py          serves on the bus DBUS_SYSTEM_BUS_ADDRESS names (demo/common.sh starts
                           a private one), prints "READY" like the mock
  demo/backend.py PLAN     also serves the screenshot plan (JSON file) as Mock.Shots(), which
                           contents/ui/ScreenshotRunner.qml reads (see demo/shots.sh)
"""
import json
import math
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "tests" / "fixtures"))
import mock_backend as mock  # noqa: E402

WORLD = json.loads((HERE / "world.json").read_text(encoding="utf-8"))
HW = WORLD["hardware"]
RENDER = HW["render"]
START = time.time()


def load(t):
    """Render load 0..1: a job that started a while ago (world: hardware.render), with small bursts."""
    phase = (t - START + RENDER["started_min"] * 60) / 60.0
    return max(RENDER["floor"], min(1.0, RENDER["base"] + RENDER["swing"] * math.sin(phase / 6.0)
                                    + RENDER["burst"] * math.sin(phase * 1.7)))


# Sensor names of the demo world -> as the service reports them (service/src/sensors.rs).
SENSOR_NAMES = {"APU": "cpu@4c", "CPU": "cpu_f75303@4d"}
FAN_NAME = "APU Fan"


def temps(t):
    x = load(t)
    return {SENSOR_NAMES.get(name, name): round(idle + rise * x, 1) for name, (idle, rise) in HW["sensors"].items()}


def fan_rpm(t):
    idle, rise = HW["fan"]["rpm"]
    return int(idle + rise * load(t))


def thermal():
    t = time.time()
    return {"temps": temps(t), "fans": [{"name": FAN_NAME, "rpm": fan_rpm(t)}], "heat_guard": False}


def history():
    now = time.time()
    return [{"ts_ms": int((now - s) * 1000), "temps": temps(now - s), "rpms": [fan_rpm(now - s)]}
            for s in range(HW["history_min"] * 60, -1, -10)]


mock.INITIAL_CONFIG["fan"]["mode"] = "curve"
mock.INITIAL_CONFIG["fan"]["curve"]["points"] = HW["fan_curve"]
mock.INITIAL_CONFIG["fan"]["curve"]["sensors"] = [SENSOR_NAMES[HW["fan"]["sensor"]]]
mock.INITIAL_CONFIG["battery"]["charge_limit_max_pct"] = {"enabled": True, "value": HW["charge_limit"]}

# Three profiles; their curves are the demo's, named as fan presets, and a quieter one.
QUIET_CURVE = [[t, round(d * 0.7)] for t, d in HW["fan_curve"]]


def curve(points):
    return dict(mock.INITIAL_CONFIG["fan"]["curve"], points=points)


def profile(name, mode, points, power, limit):
    return {"name": name, "fan": {"mode": mode, "manual": None, "curve": curve(points), "overrides": []},
            "power_profile": power, "charge_limit_max_pct": {"enabled": limit is not None, "value": limit or 100}}


mock.INITIAL_CONFIG["fan"]["presets"] = [{"name": "Leise", "curve": curve(QUIET_CURVE)},
                                         {"name": "Kühl", "curve": curve(HW["fan_curve"])}]
mock.INITIAL_CONFIG["profiles"] = [
    profile("Leise", "curve", QUIET_CURVE, "power-saver", HW["charge_limit"]),
    profile("Rendern", "curve", HW["fan_curve"], HW["power_profile"], HW["charge_limit"]),
    profile("Reise", "disabled", HW["fan_curve"], "balanced", None),
]

mock.POWER["battery"].update({
    "percentage": HW["battery_percent"], "ac_present": True, "charging": True, "discharging": False,
    "present_rate_ma": HW["charging"]["rate_ma"], "present_voltage_mv": HW["charging"]["voltage_mv"], "cycle_count": HW["cycle_count"],
    "design_capacity_mah": round(HW["design_capacity_mwh"] / HW["nominal_voltage"]),
    "last_full_charge_capacity_mah": round(HW["full_capacity_mwh"] / HW["nominal_voltage"]),
    "remaining_capacity_mah": round(HW["full_capacity_mwh"] / HW["nominal_voltage"] * HW["battery_percent"] / 100),
    "charge_limit_max_pct": HW["charge_limit"]})
mock.POWER["profile"]["active"] = HW["power_profile"]
mock.SYSTEM.update({"cpu": HW["cpu"], "hostname": WORLD["studio"]["laptop"], "model": HW["model"]})
mock.LOGS_TEXT = "".join(line.replace("{charge_limit}", str(HW["charge_limit"])) + "\n" for line in HW["log"])
mock.STATE.reset()

mock.HANDLERS["Thermal"] = lambda: json.dumps(thermal())
mock.HANDLERS["ThermalHistory"] = lambda: json.dumps(history())
if len(sys.argv) > 1:
    mock.SHOTS = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))

if __name__ == "__main__":
    mock.main()
