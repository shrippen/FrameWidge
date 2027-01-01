#!/usr/bin/env python3
"""Stand-in for framewidged (service/) on D-Bus, for the widget's tests and the demo.

Serves io.github.shrippen.FrameWidge1 with the replies the widget reads (JSON strings, see
DESIGN.md) on the bus that DBUS_SYSTEM_BUS_ADDRESS names: tests/run_unit_tests.sh and the demo
start a private dbus-daemon and point the "system bus" of the mock and the widget at it, so the
real system bus and a running framewidged are never touched. Needs PyGObject (Gio) only.

A second, test-only interface io.github.shrippen.FrameWidge.Mock has:
  Requests() -> JSON array of every call so far, each {"member", "args"}, in order.
               Used by tests to assert how many calls a debounced UI interaction produced.
  Reset()    -> clears the request log and resets the config to its initial defaults.
  SetApi(i)  -> Health() reports this api level, as an older service would (demo screenshot of
               the update hint), until Reset().
  RejectSaves(s) -> every change (WRITES) fails with this message, as without polkit's
               consent, until Reset().
  DelaySaves(i) -> SetConfig is carried out and answered this many ms late, as while polkit
               decides; other calls overtake it. Until Reset().
  FailCalibration(s) -> the next calibration fails with this message, until Reset().
  AddFutureSample() -> ThermalHistory starts with a sample an hour ahead, as after the clock
               was set back (dual boot, RTC in local time), until Reset().

Prints "READY" once the name is owned.
"""

import copy
import json
import sys
import time
from pathlib import Path

from gi.repository import Gio, GLib

BUS_NAME = "io.github.shrippen.FrameWidge"
OBJECT_PATH = "/io/github/shrippen/FrameWidge"
INTERFACE = "io.github.shrippen.FrameWidge1"
MOCK_INTERFACE = "io.github.shrippen.FrameWidge.Mock"

INTROSPECTION = f"""
<node>
  <interface name="{INTERFACE}">
    <method name="Health"><arg type="s" direction="out"/></method>
    <method name="Thermal"><arg type="s" direction="out"/></method>
    <method name="ThermalHistory"><arg type="s" direction="out"/></method>
    <method name="ThermalHistorySince"><arg name="since_ms" type="x" direction="in"/><arg type="s" direction="out"/></method>
    <method name="Power"><arg type="s" direction="out"/></method>
    <method name="SetPowerProfile"><arg name="profile" type="s" direction="in"/></method>
    <method name="StartFullCharge"/>
    <method name="CancelFullCharge"/>
    <method name="StartCalibration"/>
    <method name="CancelCalibration"/>
    <method name="Calibration"><arg type="s" direction="out"/></method>
    <method name="Versions"><arg type="s" direction="out"/></method>
    <method name="System"><arg type="s" direction="out"/></method>
    <method name="Config"><arg type="s" direction="out"/></method>
    <method name="SetConfig"><arg name="patch" type="s" direction="in"/><arg type="s" direction="out"/></method>
    <method name="Logs"><arg type="s" direction="out"/></method>
  </interface>
  <interface name="{MOCK_INTERFACE}">
    <method name="Requests"><arg type="s" direction="out"/></method>
    <method name="Reset"/>
    <method name="AddFutureSample"/>
    <method name="FailCalibration"><arg name="message" type="s" direction="in"/></method>
    <method name="RejectSaves"><arg name="message" type="s" direction="in"/></method>
    <method name="DelaySaves"><arg name="ms" type="i" direction="in"/></method>
    <method name="SetApi"><arg name="level" type="i" direction="in"/></method>
    <method name="Shots"><arg type="s" direction="out"/></method>
  </interface>
</node>
"""

# The service's defaults; default_config_matches_the_fixture in service/src/config.rs compares
# them with Config::default(). JSON: it is a reply of the service, read here without PyYAML.
DEFAULT_CONFIG_FILE = Path(__file__).resolve().parent / "default_config.json"
INITIAL_CONFIG = json.loads(DEFAULT_CONFIG_FILE.read_text(encoding="utf-8"))

# Names as the service reports them (service/src/sensors.rs).
APU = "cpu@4c"
BOARD = "local_f75303@4d"
THERMAL = {
    "temps": {APU: 55, BOARD: 48},
    "fans": [{"name": "APU Fan", "rpm": 2200}],
    "heat_guard": False
}

POWER = {
    "battery": {
        "percentage": 78, "ac_present": True, "charging": True, "discharging": False,
        "present_rate_ma": 1500, "present_voltage_mv": 12000,
        "design_capacity_mah": 4000, "last_full_charge_capacity_mah": 3600, "remaining_capacity_mah": 2808,
        "cycle_count": 42, "charge_limit_max_pct": 100, "full_charge": False
    },
    "profile": {"active": "balanced", "available": ["power-saver", "balanced", "performance"]}
}

SYSTEM = {"cpu": "AMD Ryzen 7 7840U", "memory_total_mb": 32768, "os": "Fedora Linux 44", "dgpu": None}
VERSIONS = {"uefi_version": "03.05", "mainboard_type": "FRANBMCP07", "tool_version": "0.5.0"}
LOGS_TEXT = "mock backend started\nno warnings\n"
# As service/src/dbus.rs; a test lowers it to play an outdated service.
API_LEVEL = 3
# What Health() reports with an api below API_LEVEL: the last release without it.
OLD_SERVICE_VERSION = "1.3.0"
# Screenshot plan for the demo (demo/backend.py sets it).
SHOTS = None


def thermal_history():
    # SensorsPage.qml filters history samples by `Date.now() - windowSeconds*1000`,
    # so timestamps need to be close to "now" for tests to see any data at all.
    now_ms = int(time.time() * 1000)
    future = [{"ts_ms": now_ms + 3600000, "temps": {APU: 99, BOARD: 99}}] if STATE.future else []
    return future + [
        {"ts_ms": now_ms - 20000, "temps": {APU: 50, BOARD: 45}, "rpms": [2000]},
        {"ts_ms": now_ms - 10000, "temps": {APU: 55, BOARD: 47}, "rpms": [2100]},
        {"ts_ms": now_ms, "temps": {APU: 60, BOARD: 49}, "rpms": [2200]},
    ]


def merge(dst, src):
    for key, value in src.items():
        if isinstance(value, dict) and isinstance(dst.get(key), dict):
            merge(dst[key], value)
        else:
            dst[key] = value
    return dst


IDLE = {"state": "idle", "duty_pct": 0, "progress_pct": 0, "error": ""}


class State:
    def __init__(self):
        self.reset()

    def reset(self):
        self.config = copy.deepcopy(INITIAL_CONFIG)
        self.power = copy.deepcopy(POWER)
        self.requests = []
        self.future = False
        self.reject = ""
        self.save_delay_ms = 0
        self.calibration = dict(IDLE)
        self.calibration_error = ""
        self.api = API_LEVEL
        self.version = "mock-1.0"


STATE = State()


def set_config(patch):
    merge(STATE.config, json.loads(patch))
    return json.dumps(STATE.config)


def set_api(level):
    STATE.api = level
    STATE.version = OLD_SERVICE_VERSION if level < API_LEVEL else "mock-1.0"


def set_power_profile(profile):
    if profile not in STATE.power["profile"]["available"]:
        raise ValueError("unknown profile " + profile)
    STATE.power["profile"]["active"] = profile


# [duty %, RPM], as measured in the end.
CALIBRATION_POINTS = [[0, 0], [20, 1400], [40, 2400], [60, 3300], [80, 4200], [100, 5000]]


def start_calibration():
    STATE.calibration = {"state": "running", "duty_pct": 100, "progress_pct": 0, "error": ""}


def cancel_calibration():
    STATE.calibration = dict(IDLE)


def calibration():
    """A step further with every call: done at the fourth; FailCalibration ends it at the second."""
    now = STATE.calibration
    if now["state"] != "running":
        return json.dumps(now)
    now["progress_pct"] += 30
    now["duty_pct"] -= 20
    if STATE.calibration_error and now["progress_pct"] > 30:
        STATE.calibration = dict(IDLE, state="failed", error=STATE.calibration_error)
    elif now["progress_pct"] > 90:
        STATE.calibration = dict(IDLE, state="done")
        fans = [{"index": i, "points": CALIBRATION_POINTS} for i in range(len(THERMAL["fans"]))]
        STATE.config["fan"]["calibration"] = {"points": CALIBRATION_POINTS, "fans": fans, "updated_at": int(time.time())}
    return json.dumps(STATE.calibration)


def set_full_charge(running):
    STATE.power["battery"]["full_charge"] = running


# member -> function(*string args) -> reply string, or None for no reply value.
# demo/backend.py replaces entries.
HANDLERS = {
    "Health": lambda: json.dumps({"cli_present": True, "service_version": STATE.version, "api": STATE.api}),
    "Thermal": lambda: json.dumps(THERMAL),
    "ThermalHistory": lambda: json.dumps(thermal_history()),
    # Filters whatever ThermalHistory serves, so demo/backend.py's history serves both.
    "ThermalHistorySince": lambda since_ms: json.dumps(
        [s for s in json.loads(HANDLERS["ThermalHistory"]()) if s["ts_ms"] > since_ms]),
    "Power": lambda: json.dumps(STATE.power),
    "SetPowerProfile": set_power_profile,
    "StartFullCharge": lambda: set_full_charge(True),
    "CancelFullCharge": lambda: set_full_charge(False),
    "StartCalibration": start_calibration,
    "CancelCalibration": cancel_calibration,
    "Calibration": calibration,
    "Versions": lambda: json.dumps(VERSIONS),
    "System": lambda: json.dumps(SYSTEM),
    "Config": lambda: json.dumps(STATE.config),
    "SetConfig": set_config,
    "Logs": lambda: LOGS_TEXT,
}

MOCK_HANDLERS = {
    "Requests": lambda: json.dumps(STATE.requests),
    "Reset": lambda: STATE.reset(),
    "AddFutureSample": lambda: setattr(STATE, "future", True),
    "SetApi": set_api,
    "FailCalibration": lambda message: setattr(STATE, "calibration_error", message),
    "RejectSaves": lambda message: setattr(STATE, "reject", message),
    "DelaySaves": lambda ms: setattr(STATE, "save_delay_ms", ms),
    "Shots": lambda: json.dumps(SHOTS),
}


WRITES = ("SetConfig", "SetPowerProfile", "StartFullCharge", "CancelFullCharge", "StartCalibration", "CancelCalibration")


def on_call(_conn, _sender, _path, interface, member, params, invocation):
    args = list(params.unpack())
    handlers = HANDLERS if interface == INTERFACE else MOCK_HANDLERS
    if interface == INTERFACE:
        STATE.requests.append({"member": member, "args": args})
        if member in WRITES and STATE.reject:
            invocation.return_dbus_error("org.freedesktop.DBus.Error.AccessDenied", STATE.reject)
            return
    if member == "SetConfig" and STATE.save_delay_ms:
        GLib.timeout_add(STATE.save_delay_ms, answer, handlers, member, args, invocation)
        return
    answer(handlers, member, args, invocation)


def answer(handlers, member, args, invocation):
    """Returns None: as a GLib timeout it runs once."""
    try:
        reply = handlers[member](*args)
    except (KeyError, ValueError) as error:
        invocation.return_dbus_error("org.freedesktop.DBus.Error.InvalidArgs", str(error))
        return
    invocation.return_value(None if reply is None else GLib.Variant("(s)", (reply,)))


def main():
    # Gio's system bus honours DBUS_SYSTEM_BUS_ADDRESS.
    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM, None)
    node = Gio.DBusNodeInfo.new_for_xml(INTROSPECTION)
    for iface in node.interfaces:
        bus.register_object(OBJECT_PATH, iface, on_call, None, None)

    loop = GLib.MainLoop()
    Gio.bus_own_name_on_connection(bus, BUS_NAME, Gio.BusNameOwnerFlags.NONE,
                                   lambda *_: print("READY", flush=True),
                                   lambda *_: (print("name lost", file=sys.stderr), loop.quit()))
    try:
        loop.run()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
