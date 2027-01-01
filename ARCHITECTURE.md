# Architecture

How this repository is meant to be built. Where the code differs today is listed under
"Known deviations". Change this file in the PR that changes the structure.

## What it does

A Plasma widget for Framework laptops: it shows temperatures, fan speeds, battery and
power profile, and lets the user set a fan curve and a charge limit. A small service
running as root does the work on the hardware; the widget only talks to that service.

## Building blocks

| Path | Its one task |
|---|---|
| `service/src/dbus.rs` | The service's interface for the widget, on the system bus. The schema is described in `DESIGN.md`. |
| `service/src/control.rs` | The one control loop: steps fans, charge settings and history, each at its interval. |
| `service/src/fan.rs`, `battery.rs` | The rules: fan curve with hysteresis, keeping the charge limit and lifting it for one full charge. |
| `service/src/heat.rs` | The heat guard: when the laptop is too hot for a manual duty. `fan.rs` asks it. |
| `service/src/calibration.rs` | Measuring the speed of each fan per duty: what D-Bus and the loop share about it, and its steps. |
| `service/src/telemetry.rs` | The recent history for the graph. |
| `service/src/config.rs` | The settings on disk and their defaults, in the schema the widget reads and writes. |
| `service/src/sensors.rs` | One set of sensor names and readings, whichever driver produced them. A shared vocabulary, not a layer; the setting types of `config.rs` are shared the same way. |
| `service/src/tool.rs`, `parse.rs`, `sysfs.rs` | The drivers: `framework_tool` (writes to the embedded controller) with the parsers of its output, and the kernel's view (reads). |
| `service/src/profiles.rs`, `system.rs` | The system's power profile through its own daemon; host facts and the service log. |
| `service/src/main.rs`, `service/data/` | Start and wiring of the service; its systemd unit, D-Bus policy and polkit action. |
| `package/contents/ui/js/Api.js` | The widget's only way to the service. |
| `package/contents/ui/js/` (other files) | Pure logic without QML: the shown temperature and fan speed, when to warn about heat, colour bands, curve coordinates, shaping the history for the charts, readable sensor names, what the popup remembers, the rules of the fan curve presets and of profiles, the time the battery lasts, the right-click menu. |
| `package/contents/ui/*.qml` | The widget: the panel item, the popup with its pages (fan, sensors, battery, profiles), the settings pages, the curve editor; on the fan page `FanPresets.qml` (with `SavePresetDialog.qml`), `CurveSettings.qml` and `AdvancedSection.qml`; `HistoryChart.qml` draws a history in either style, on the profiles page `ProfileRow.qml`, `SaveProfileDialog.qml` and `PowerProfilePicker.qml`; `UndoLine.qml` restores a deleted preset or profile; `SensorRow.qml` and `HistoryWindow.qml` are the sensor list and time window of the sensors page; `ServiceConfig.qml` holds the service's settings for the pages and why a change failed, `UpdateCheck.qml` asks the website for a new version once a day (the only network access), `TempWarning.qml` sends the heat notification, `ActivityPresets.qml` loads the fan curve preset of the Plasma activity one changes to, `ContextMenu.qml` makes the entries of the right-click menu. |
| `package/contents/ui/Kante/`, `KantePlasma/` | Synced copies of the design system. Never edited here. |
| `package/contents/config/`, `package/metadata.json` | The widget's own settings and its description for Plasma. |
| `tests/`, `service/tests/` | QML unit tests against a stand-in service, smoke tests; tests of the service. |
| `demo/` | A stand-in service with made-up data for screenshots. Not in a release. |
| `install.sh`, `scripts/`, `po/`, `dist/`, `docs/`, `contrib/` | Installing the service, packaging and release notes, translations, released packages, landing page and store text, a patch for Plasma. |
| `tools/` | The structure check (synced copy). |

## Layers

```
 widget (user, Plasma)               service (root, systemd)

 pages, editors (QML) ─► js/ pure logic
        │
        ▼
   js/Api.js ─── system bus ───►  dbus.rs               control.rs
                                  answers the widget    the one loop, on a timer
                                   │        │              │      │       │
                                   │        ▼              ▼      │       ▼
                                   │   config (settings, presets) │   fan, battery,
                                   │   telemetry (history)        │   calibration (the rules)
                                   │   battery (full charge: on)  │
                                   │   calibration (start, stop)  │
                                   │ reads                  reads │       │ write fan
                                   ▼                              ▼       ▼ duty, charge
                  drivers: sysfs (kernel), tool + parse (framework_tool),
                           profiles (power profile daemon), system (host)

 sensors.rs and the types of config.rs: the words the blocks above share
```

- The widget never touches hardware, files of the system or programs. Everything goes
  through `Api.js` to the service; no other file talks to D-Bus.
- The service is the one source of what a setting means and of its default. The widget
  shows and edits what the service reports and keeps no copy of defaults.
- What a fan curve means (its end points, hysteresis) is decided in `fan.rs`. Where the
  widget must draw the same curve, it uses one function that a test holds equal to the
  service's numbers.
- In the service only the drivers know `framework_tool`, its output and sysfs paths.
  The rules read the names and readings of `sensors.rs` and write through the functions
  of the `tool` driver. `battery.rs` also takes the battery's state and the time since
  boot from `sysfs`: a full charge ends by them.
- The service has two ways in: `dbus.rs` when the widget asks, `control.rs` on its
  timer. Neither calls the other; they meet in the settings, the history,
  the full charge (`battery.rs`) and the calibration (`calibration.rs`), which one starts
  and the other carries out and ends.
- `dbus.rs` decides nothing. It reads and changes settings through `config`, takes the
  history from `telemetry`, starts and cancels a full charge and a calibration, and for an answer reads a driver directly (temperatures,
  battery, versions, profile, host). Of the drivers it writes only the power profile.
- `control.rs` reads the settings and the power source each tick, the temperatures
  only when a due step needs them; it hands the readings to the rules and the history,
  and switches the preset in the settings when the power source changes.
- Fans and charging are written by the rules alone; while a calibration runs, `control.rs`
  steps it in place of `fan.rs`, which gets the fans back. One exception: when the service
  stops, `main.rs` hands the fans back to the embedded controller and has `battery.rs` write
  the limit once more.
- Logic of the widget that needs no QML lives in `js/` and has tests; a page holds
  layout and wiring.
- A thing shown in both styles (system, Kante) has its texts, commands and rules once;
  the two styles differ in looks only.
- A colour for a value or a sensor is chosen in `js/ColorGrading.js`, nowhere else.
- The stand-ins for the service (`tests/fixtures/`, `demo/backend.py`) answer in the
  service's schema and with its defaults.
- The widget offers only what works: no page, dialog or field nothing reaches.

## Where new things go

| Change | Touch |
|---|---|
| A new value from the hardware | A driver (`sysfs.rs` or `tool.rs` with `parse.rs`), `sensors.rs`, `dbus.rs`, `DESIGN.md`, both stand-ins, then `Api.js` and a page |
| A new setting | `config.rs` (name and default), the rule that uses it, `DESIGN.md`, the page that edits it, both stand-ins |
| A new rule for fans or charging | `fan.rs` or `battery.rs`, with a test in the service |
| A new page or control in the popup | A QML file in `package/contents/ui/`; its logic in `js/` with a test in `tests/qml/`; new texts through `po/update.sh` (German included) |
| A new colour rule | `js/ColorGrading.js` |
| A design element that is missing | Kante, then `scripts/sync-kante.sh`; never the copies here |
| Something run as root or installed on the system | `service/data/`, `install.sh`; the owner confirms |
| A release | The steps in `RELEASE.md`: `CHANGELOG.md`, the version in `package/metadata.json` and `service/Cargo.toml`, landing page |

## Known deviations

- The service reports a field it never fills (`dgpu` in `system.rs`; `AUDIT.md`, finding 1).
- In the Kante styles the fan curve and its markers run flat beyond the outer points, not to
  the service's end points: `KanteCurveEditor` has no setting for it yet (`AUDIT.md`,
  finding 2, fixed for the System style).
- The default colour bands stand in `ColorGrading.js` and in `main.xml`, and `BandEditor.qml`
  resolves theme colours itself (`AUDIT.md`, finding 6).
- The fan page copies a curve into its fields in two places (a loaded preset, the
  service's settings), with different stand-ins for missing fields (`AUDIT.md`, finding 7).
- The curve editor holds logic without QML: it places captions and keeps points in order
  (not in `AUDIT.md`).
- `js/Presets.js` keeps a copy of the service's curve defaults: to tell which preset runs
  and to move presets of version 1.2 into the service. A test holds it equal to
  `tests/fixtures/default_config.json`.
