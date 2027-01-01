# Design Decisions

This document records the architectural, visual, and UX decisions made for FrameWidge.

**Visual design standard**: [shrippen/shrippen.github.io](https://github.com/shrippen/shrippen.github.io) — Gruvbox-inspired, warm, dark-first palette with Rajdhani headings. All landing pages, badges, and branding assets follow that shared design language. Plasma widget UI defers to `Kirigami.Theme.*` for interactive elements; only brand accent (`#E8DCC4`) and semantic colors are used for non-theme-dependent elements (icon marks, priority bands, badges).

---

## Architecture

### QML widget plus own service (framewidged)

```
┌──────────────┐  system D-Bus          ┌───────────────────────────────────┐
│ Plasma widget│ ─────────────────────▶ │ framewidged (Rust, root)          │
│ (pure QML)   │  io.github.shrippen.   │  one control loop: fans, charge,  │
└──────────────┘    FrameWidge1         │    history, preset switch         │
                                        │  reads:  sysfs (hwmon cros_ec,    │
                                        │          power_supply)            │
                                        │  writes: framework_tool → EC      │
                                        │  profile: power-profiles-daemon   │
                                        └───────────────────────────────────┘
```

The plasmoid is a pure QML frontend. Everything privileged runs in `framewidged` (`service/`), a small Rust systemd service. It does only what nothing else on the system does: fan curve enforcement, charge limit and rate, and the history for the sensor graph.

- **Reads come from sysfs**, not from `framework_tool`: temperatures and fan speeds from the EC hwmon driver (`cros_ec`, Linux 6.11+), battery and charger from `power_supply`. No process per poll, no EC traffic, no root needed for reading. The sensors carry the names of the current `framework_tool` (0.6.6): temperatures as the EC names them (`cpu@4c`; `framework_tool` 0.6.6 and the kernel's hwmon labels ask the EC with the same command, verified on a Framework 13 AMD), fans by model from the SMBIOS product name (`APU Fan`; `Left Fan`/`Right Fan` on a 16). `sensors::canonical` maps the names `framework_tool` 0.6.5 and older printed (`APU`, `F75303_CPU`, ...), so saved curves keep working. Without the hwmon driver (older kernels) `framework_tool --thermal` reads, under the same names.
- **Writes go through `framework_tool`**: fan duty, auto fan, charge limit and rate. It also reads the charge limit and the firmware versions, which sysfs lacks.
- **Power profiles belong to power-profiles-daemon** (or tuned-ppd): it owns governor, EPP and platform profile, and Plasma's battery applet switches it. The service only reads and sets the profile, so two programs never fight over cpufreq. Until this change the service wrote cpufreq itself and needed a reconciler that waited a minute before overwriting a foreign value.
- **One control loop** instead of a thread per task: each tick reads once if a due step needs it (the history, a curve, per-fan manual duties until two readings agreed on the fan count, any manual duty every 5 s; without the EC hwmon driver a reading is a `framework_tool` call), then steps the fans (at the curve's poll interval), the charge settings (every second, written only on change or every ten minutes) and the history (telemetry poll interval).

**Until 1.2** the widget used the REST API of [framework-control](https://github.com/ozturkkl/framework-control) by Kemal Ozturk. framework-control 0.5.5 (October 2026) moved the fan settings into profiles and the widget's fan writes were silently dropped. Upstream takes no PRs, its API changes with its web UI, and the part FrameWidge needs is small and stable: the `framework_tool` calls and output parsers, the cpufreq sysfs files and the curve state machine (all untouched upstream since July 2026). So the service carries that part itself, ported from framework-control (MIT, credited in LICENSE and the source files), and keeps the API schema the widget already spoke.

The EC stays behind `framework_tool` (FrameworkComputer/framework-system, BSD-3): Framework's own tool knows the per-model EC commands; talking to `/dev/cros_ec` directly would make this project responsible for that.

What framewidged leaves out compared to framework-control: web UI, self-update, battery history, its own cpufreq control (see above), TDP/thermal limits via ryzenadj (Windows-only upstream).

### No C++ / CMake build step for the widget

The plasmoid is a pure QML package installed via `kpackagetool6`. The service is a separate binary: release builds download it from the GitHub release (static musl build), the `main` channel builds it with cargo.

### D-Bus with polkit, not HTTP

The service owns `io.github.shrippen.FrameWidge` on the system bus; the widget calls it through Plasma's QML D-Bus module (`org.kde.plasma.workspace.dbus`, Plasma 6.1+) in `js/Api.js`. Replies are JSON strings in the schema below: one stable D-Bus signature while the schema grows.

- **Who may change settings:** polkit action `io.github.shrippen.FrameWidge.configure`, allowed for the active local session without a password, otherwise an admin password. Reading is open to every local user (`service/data/io.github.shrippen.FrameWidge.conf`). With the earlier loopback HTTP API every local process and every web page in a browser could reach the port; the API needed Content-Type and Host checks against pages.
- **No port:** nothing to configure, no clash with framework-control's port.
- **Tests and demo:** the widget only uses the system bus. Tests and the demo start a private `dbus-daemon` and set `DBUS_SYSTEM_BUS_ADDRESS` to it, for the widget and for the stand-in (`tests/fixtures/mock_backend.py`); the service tests run the real binary with `--session` on a private bus. No test or demo switch in the shipped widget.

### Fan safety

`ExecStopPost=framewidged --restore-fan` hands the fans back to the EC's own curve whenever the service stops or crashes, so a fan never stays at a fixed duty without its control loop. The same call writes the configured charge limit again.

A manual duty does not follow the temperature. So the service looks at the hottest sensor every 5 s in manual mode; from 90 °C the EC gets the fans, below 80 °C the set duty applies again (`heat.rs`). The settings keep the duty. If every fan is set to 100 % it stays: the EC could only slow them down. Without a temperature the duty stays as it is. The popup says when the guard is on, and warns below 20 %.

### Charge full once

`StartFullCharge` lifts the charge limit to 100 % until the battery is full. It is a flag in the service's memory; the config keeps the user's limit all the time. So the limit comes back when the battery reports 100 %, the charger is unplugged, the user cancels, the laptop wakes from sleep (nobody saw whether it was unplugged meanwhile), a day has passed (a battery that never reports 100 %), the service restarts (the control loop writes the config), or the service stops or crashes (`ExecStopPost`). After a power cut the service writes it at the next boot. While the laptop sleeps on the charger nothing runs, so the EC keeps 100 % until it wakes.

A failed write is repeated: by the running service after 20 s, three times, then every 10 minutes (a call that hung only every 10 minutes: it holds up the fan control); by `--restore-fan` every second for 5 s, first the fans, then the limit.

---

## Polling

While the popup is open, the widget polls every `pollIntervalMs`. Closed, it polls every fifth interval (10 s by default) so the tray value stays current; `debugBackgroundPolling` (General page, on by default, name kept from 1.4.1) turns that off. The heat warning (`tempAlert`) polls every 10 s at most even then. The service logs no calls, so polling leaves the journal alone.

---

## Service States

The widget handles three states:

| State | Condition | UI |
|-------|-----------|-----|
| **offline** | Health poll fails | OfflineHint with install command and systemctl hint |
| **cli_missing** | Health returns `cli_present: false` | Warning about missing `framework_tool` |
| **ok** | Health returns successfully with CLI present | Full tabbed interface |

A change the service refuses (polkit, an invalid value) shows as a message above the page with the reason, and the page reads the real values again.

---

## UI Layout

### Compact representation (tray)

- Custom monochrome chip glyph (`icons/framewidge.svg`), rendered via `Kirigami.Icon { isMask: true }` so it recolors to match the panel like Breeze's own symbolic icons; opacity 0.4 when offline
- Tooltip with CPU temp, fan RPM (of the fastest fan) and battery SoC
- Configurable via `compactDisplay` (temp/RPM/SoC/icon-only), `compactShowIcon` (bool): the latter, when true and a data mode is selected, stacks the icon above the number instead of one replacing the other — and `compactOverlayScale` (int, 50–200 %): scales the data overlay's size
- The overlay text stands on a translucent background, colored by the displayed value through user-configurable bands (`compactOverlayBands`, JSON: per mode an ordered list of `{upTo, color}` thresholds, last band open-ended). Band colors are theme tokens (`positive`/`neutral`/`negative`/…, resolved against the active Breeze scheme at render time) or custom `#rrggbb` values picked in the KCM color dialog; any number of bands ≥ 1 works, editable per mode in the KCM with reset-to-defaults. The status dot in icon-only mode and the dot in the popup's header use the temperature bands too

### Full representation (popup)

Tabs instead of the web UI's side-by-side panels — a popup can't render four columns.

| Tab | D-Bus methods | Notes |
|-----|--------------|-------|
| Sensors | `ThermalHistorySince` | Temperature chart, fan speed strip on the same time axis, list of sensors (range, current value, click hides the line), window of 1, 5 or 30 min |
| Fan | `Config`, `SetConfig`, `Thermal`, `StartCalibration`, `CancelCalibration`, `Calibration` | From the top: curve presets (every mode; choosing loads; the running one is "active"; delete with 8 s undo; stored by the service, optionally applied by Plasma Activity or by the service on plug/unplug), live line, mode selector, settings per fan, CurveEditor or duty slider with heat hint, sensors, "Advanced" (closed: hysteresis, rate limits and poll, or the calibration dialog) |
| Profiles | `Config`, `SetConfig`, `Power`, `SetPowerProfile` | Profiles (apply, save, delete with 8 s undo), below them AC state and the system power profile (power-profiles-daemon) |
| Battery | `Power`, `Config`, `SetConfig`, `StartFullCharge`, `CancelFullCharge` | Info bar (with the time until empty, or until the limit while charging, at the current of now) + charge limit slider, "Charge full once" + rate limit with SoC threshold |

The popup remembers, in the widget's settings, the sensors switched off (raw names, so new ones show), the time window and the tab shown last. Sensors have readable names (`js/SensorNames.js`); unknown ones keep the raw name, which is also the tooltip.

The right-click menu (`ContextMenu.qml`) switches the fan mode, loads a preset and starts "Charge full once"; the tooltip names the fan mode and the running preset. Opening the menu asks for the state; the answer changes the entries in place, and only another set of entries (a new preset) makes them anew.

### Profiles

A profile (`profiles` in the settings: name, `fan` with mode, manual, curve and overrides, `power_profile`, `charge_limit_max_pct`) holds what the three pages set, under one name. The service only checks and keeps it; the widget applies it with the calls it has (`js/Profiles.js`), so nothing new runs as root:

1. `SetConfig` with `fan` and `battery.charge_limit_max_pct`.
2. Only if that worked, `SetPowerProfile`, when the profile has one, the system offers it and another is active.

"active" is not stored: it is the profile whose settings are in effect (of equal ones the last chosen). Settings the fan mode does not use do not count, nor does "Charge full once". A profile without power profile matches any. Saving takes the current state, a name already used is overwritten. Profiles are not in the right-click menu. A service without `profiles` in its settings gets a note instead of the list.

There is no in-popup "Settings" tab: system info, telemetry poll config, and the log viewer all live in the right-click **Configure...** dialog's "System Info" page instead (`ConfigSystemInfo.qml`), alongside the existing "General" page (`ConfigGeneral.qml`) — see "Settings live in one place" below for why.

### Settings live in one place

Configuration used to be split across two places: the widget's own KConfig settings (service port, poll interval, tray display) lived in the right-click "Configure..." dialog, while server-side settings and read-only info (system/version info, telemetry poll rate, logs, web UI link) lived in a "Settings" tab inside the popup. This was confusing — two different places both called "settings" for the same widget. Everything now lives in the Configure dialog, as two KCM pages: **General** (the widget's own KConfig entries) and **System Info** (everything that used to be the popup tab).

The System Info KCM page is fully self-contained: it fetches its own data directly from the service via `Api.js`, rather than reading `root.configData`/`root.thermalData` the way popup tabs do. This is a hard architectural constraint, not a style choice — a KCM page (`ConfigCategory.source`) is loaded into the System Settings/"Configure..." dialog's own QML context, which is a separate object tree from `main.qml`'s `PlasmoidItem` (`root`); it has no access to `root`'s custom properties or functions, only to `plasmoid.configuration` (the KConfigXT-backed settings) which both contexts share.

### Fan curve presets and Activity auto-activation

Saved fan curve presets (`fan.presets`: name, curve, Activity id, power source) are stored by the service. A preset tagged with a power source (`ac` or `battery`) is applied by the service itself when the laptop is plugged in or unplugged, also with the widget closed; it reacts to the change only, so a curve chosen by hand stays until the next plug event. One preset per power source. Up to 1.2 the presets lived in the widget's KConfig (`fanCurvePresetsJson`); `FanPage` moves them into the service once.

The running preset is not stored: it is the one whose curve equals `fan.curve` in curve mode (`js/Presets.js`; missing fields count as the service's defaults, sensor order does not count), so it is also found after a restart or a switch by the service. Of equal ones the last chosen wins.

A preset can optionally be tagged with a Plasma Activity id. `ActivityPresets.qml`, created by `main.qml`, loads it when that Activity becomes current, also with the popup never opened: it saves `fan.mode: curve` and the preset's `fan.curve`, other settings stay. Only a change switches; the first Activity reported (login, restart of Plasma) does not, so settings made by hand stay. A change before the service's settings are read is caught up once they are. This uses `org.kde.activities`' `ActivityModel`, tracked via an `Instantiator` (`id`/`name`/`current` roles) rather than any polling — verified empirically against `org.kde.ActivityManager`'s D-Bus API (`busctl --user call org.kde.ActivityManager /ActivityManager/Activities org.kde.ActivityManager.Activities CurrentActivity`) before shipping, since no documentation for this specific QML API surface was found. Auto-activation by *running program* was considered and explicitly rejected: a pure-QML plasmoid has no sanctioned way to enumerate processes without a native helper (which "No C++ / CMake build step" above rules out); the service could do it, but this was not requested.

### Offline hint

When the service is unreachable, the full representation shows:

- Disconnect icon + heading
- Copyable install command (`curl ... | bash`)
- Copyable systemctl start command

---

## Fan Curve Editor

Interactive Canvas element with:

- Grid: 0–100 °C x-axis, 0–100% duty y-axis, 20-unit gridlines
- Click to add point, drag to move, double-click to remove (minimum 2 points)
- Points sorted by temperature after every interaction
- Line segments between points, and to the service's end points 0 °C / 0 % and 100 °C / 100 % (System style; no spline interpolation in the editor — the backend handles interpolation)

### Calibration

`StartCalibration` lets the service measure which speed each fan reaches at which duty (`service/src/calibration.rs`). The widget only starts it and shows how far it is; up to 1.4 its dialog, which nothing opened, would have driven the fans itself through `SetConfig` and left them at the last duty if it went away.

1. The control loop steps through the duties [100, 80, 60, 40, 20] in place of the user's mode. The config keeps the user's mode all the time.
2. At each duty it waits 3 s, then until five readings in a row (every 500 ms) lie within 60 RPM, at most 10 s in all, and takes their median per fan.
3. It adds [0, 0], sorts and saves the tables to `fan.calibration`: `fans` holds `{ index, points }` per fan, `points` the first fan's as before.
4. The fans go to the EC, then the user's mode applies again.

It ends early, with step 4 and nothing saved, when the user cancels or closes the dialog or the popup, nobody has asked for `Calibration` for 5 s (plasmashell crashed), the EC refuses a duty, no temperature or fan can be read, a sensor reaches 90 °C, or no fan turns at 100 %. If the service itself stops or crashes, `ExecStopPost` hands the fans to the EC; a calibration does not resume.

The Fan tab shows the measured speed beside a manual duty.

### Settings per fan

With several fans (Framework 16) the Fan tab has a choice "All / fan 1 / fan 2". A fan follows the settings for all fans until "Own settings for this fan" gives it a manual duty or a curve of its own (`fan.overrides`: `{ index, manual, curve }`), each for its mode. The poll interval and presets are for all fans. When a setting goes away the service hands the fans to the EC before it sets the others, so that none stays at its last duty.

---

## Visual Design (Landing Page & Branding)

All web-facing assets follow [shrippen/shrippen.github.io](https://github.com/shrippen/shrippen.github.io):

- **Palette**: Gruvbox warm-dark (`--bg0: #282828`, `--fg1: #ebdbb2`, `--accent: #e8dcc4`, `--blue: #83a598`)
- **Typography**: Rajdhani 600/700 for headings, system sans for body, JetBrains Mono for code
- **Layout**: Landing page template (hero → install card → screenshot → features → prerequisites → footer)
- **Badges**: shields.io with `labelColor=1c1c20`, version in `e8dcc4`, tech in `83a598`, license in `a89984`
- **No light mode** for landing pages

### Plasma widget visual rules

The System style follows "brand-accented Kirigami": close to native Plasma, with its own header and the brand accent. Not chosen: dashboard tiles, icon-only sidebar tabs, ambient tray gauge (ring or arc in the tray icon: open, #52).

- All interactive UI colors from `Kirigami.Theme.*` — never hardcode palette hex for buttons, text, selection
- Brand accent `#E8DCC4` only for: icon mark fill in About/header, version badges
- Canvas charts use `Kirigami.Theme.highlightColor` for the curve line, `Kirigami.Theme.disabledTextColor` for grid, `Kirigami.Theme.textColor` for labels and points
- Sensor colors: by the sensor's place in the sensor list, the same on every page, HSL lightness tuned per light/dark color scheme (see `ColorGrading.sensorColor`)
- Tab bar icons must be monochrome: use a real Breeze `*-symbolic` icon name via `icon.name` (auto-tints to match theme text color). Always use a real theme icon here, never a custom `icon.source` + custom `contentItem` — `icon.color` does **not** recolor an arbitrary `icon.source` on `QQC2.TabButton` (only named theme icons auto-tint), and a hand-built `contentItem` isn't measured by `QQC2.TabBar`'s width allocation the same way `icon`+`text` is, which visibly overflowed into the next tab when tried for the former Power tab. Search the installed Breeze theme (`find /usr/share/icons/breeze -iname '*<concept>*symbolic*'`) for a reasonable semantic fit before picking one; the tray icon (`icons/framewidge.svg`, `Kirigami.Icon { isMask: true }`) is a different, unrelated case — `Kirigami.Icon`'s masking is proven reliable, it's specifically `QQC2.TabButton`'s icon pipeline that doesn't support it
- **Style setting (System / Kante / Kante Light)**: `visualStyle` in `main.xml`, bound to `KanteStyle.kind` in `main.qml`. System is the default and renders the plain Plasma popup; Kante draws over it (skins, `KanteTabBar`, `KanteEmptyState`, `KantePlasma*` wrappers), never changes the platform controls. The Kante modules in `package/contents/ui` are vendored unchanged (a Plasma Store package cannot use import paths); elements Kante lacks are added to Kante, not built here. Kante 1.9 is vendored. In the Kante styles the fan curve is `KanteCurveEditor` (live sensor readings as `markers`, handles in text colors), the Sensors charts `KanteLineChart` (`axis`, hover read-out, lines colored by `KanteStyle.dataColor` in sensor-list order), the sensor list `KanteListRow`, its window choice `KanteSegmented` and the tray color bands `KanteBandSection` (`KanteBandEditor` with `pick`, converted from and to the stored thresholds by `ColorGrading.toKanteBands`/`fromKanteBands`); the offline commands are `KanteCommandBox`. System keeps the Canvas editor and charts (`HistoryChart.qml`) and `BandEditor`, which also holds the band state for the settings page.
- The popup's width is fixed (`Layout.minimumWidth == maximumWidth == preferredWidth` in `FullRepresentation.qml`); only height is resizable, since the tab content (sliders, combo boxes, the curve graph) doesn't reflow sensibly when squeezed or stretched horizontally

---

## Install Strategy

### install.sh

Wrapper script that installs both service and plasmoid:

1. Check prerequisites (`kpackagetool6`, `curl`, `sha256sum`)
2. Download this repo at the chosen channel's tag or `main`
3. Service: the release asset `framewidged-x86_64-linux`, checked against the release's `SHA256SUMS` (releases up to 1.4.1 have none: a warning), or a cargo build on `main`, to `/usr/local/bin`, `service/data/framewidged.service` to `/etc/systemd/system`, the D-Bus policy to `/etc/dbus-1/system.d`, the polkit action to `/usr/share/polkit-1/actions`, `framework_tool` 0.6.6 (fixed checksum in the script) from FrameworkComputer/framework-system to `/usr/local/lib/framewidge` unless one is on PATH. A framework-control unit is disabled; `Conflicts=` stops it. framewidged imports `/etc/framework-control/config.json` on its first start (fan settings of the active profile, battery, telemetry; its cpufreq settings are left to power-profiles-daemon).
4. Install plasmoid via `kpackagetool6 -t Plasma/Applet -i package/`

Service install requires `sudo`; plasmoid install does not.

### Uninstall

`uninstall.sh` removes the plasmoid and, if confirmed, the service with its settings (`/var/lib/framewidged`).

### Release channels

The install script offers three channels:

| Channel | Source | Use case |
|---------|--------|----------|
| **Stable** (default) | Latest GitHub release **not** marked pre-release | Recommended for daily use |
| **Beta** | Latest GitHub release tagged as pre-release (`beta`, `alpha`, `rc`) | Early access to new features, may have bugs |
| **Main** | `main` branch HEAD | Bleeding edge, no stability guarantees |

The channel selection is interactive — the user picks `1/2/3` at install time. The script resolves the correct tag or branch via the GitHub API and downloads the matching tarball.

**Current state**: Every release so far is stable (1.0 to 1.4.1); there is no pre-release, so Beta installs the latest stable one.

### AUR / copr

Planned for after MVP. Not yet implemented (#51).

---

## What is NOT ported

These features from the web UI are intentionally excluded:

| Feature | Reason |
|---------|--------|
| RyzenAdj install/uninstall | Windows-only |
| Version mismatch gate | Compared a hosted web UI with the service. The widget has its own check: a service below `Api.REQUIRED_API` gets "Service Out of Date" instead of the pages |
| DaisyUI themes | Plasma has its own theming |
| Browser shortcuts | Not applicable |
| Update apply (`POST /update/apply`) | Service self-update is better handled by the package manager |

---

## Licensing

- **This project**: MIT
- **Service** (`service/`): MIT. The `framework_tool` parsers and the fan curve state machine are ported from [ozturkkl/framework-control](https://github.com/ozturkkl/framework-control) by Kemal Ozturk (MIT); each such file names its source.
- **framework_tool**: BSD-3-Clause ([FrameworkComputer/framework-system](https://github.com/FrameworkComputer/framework-system)), downloaded by install.sh, not bundled
- **No code copied** from the Svelte frontend — the QML is written from scratch
- **Credit** to the original author in LICENSE and README
- Upstream does not accept PRs — this is an independent project

---

## API Reference (D-Bus)

Bus name `io.github.shrippen.FrameWidge`, object `/io/github/shrippen/FrameWidge`, interface `io.github.shrippen.FrameWidge1`. Every method returns a JSON string unless noted.

| Method | Returns | Used by |
|--------|---------|---------|
| `Health()` | `cli_present`, `service_version`, `api` | Health polling (all states); below the widget's `Api.REQUIRED_API` the popup asks for a service update |
| `Thermal()` | `temps` (name → °C), `fans` (name, rpm), `heat_guard` (too hot for the manual duty, the EC has the fans; since 1.5) | Live temps/RPMs, sensor discovery |
| `ThermalHistory()` | samples `ts_ms`, `temps`, `rpms` | widgets up to 1.3 |
| `ThermalHistorySince(x since_ms)` | the samples newer than `since_ms` | SensorsPage graph: first the window, then only new samples |
| `Power()` | `battery` (sysfs plus EC charge limit and `full_charge`), `profile` (`active`, `available`) or null | ProfilesPage, BatteryPage, tray |
| `SetPowerProfile(s)` | nothing; polkit | ProfilesPage |
| `StartCalibration()`, `CancelCalibration()` | nothing; polkit | CalibrationDialog; shown only from `Health().api` 3 (since 1.5) |
| `Calibration()` | `{ state: idle, running, done or failed; duty_pct, progress_pct, error }`; asking keeps a calibration going | CalibrationDialog, every 500 ms |
| `StartFullCharge()`, `CancelFullCharge()` | nothing; polkit | BatteryPage; shown only if `Power().battery` has `full_charge` (since 1.5) |
| `Config()` | the settings | All pages (seed UI) |
| `SetConfig(s patch)` | the new settings; polkit | All pages |
| `System()` | `cpu`, `memory_total_mb`, `os` | System Info page |
| `Versions()` | BIOS, mainboard, EC and tool versions | System Info page |
| `Logs()` | plain text, last 500 journal lines | System Info page |

The schema of `Config` is in `service/src/config.rs`; `SetConfig` takes a partial patch (objects merge, everything else replaces), validated before it is saved. Settings live in `/var/lib/framewidged/config.json`.
