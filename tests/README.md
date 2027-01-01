# Tests

- **Unit tests** (`tests/qml/`): page logic (config seeding, debouncing, patch building, coordinate math, color grading). Headless via `qmltestrunner`, no Plasma session.
- **Smoke tests** (`tests/smoke/`): broken imports, invalid package, widget failing to load in a real Plasma host.

```sh
tests/run_all.sh                               # everything
tests/run_unit_tests.sh                        # all unit tests
tests/run_unit_tests.sh 'tst_FanPage*.qml'     # one file
tests/smoke/smoke_package.sh                   # lint + package validation
tests/smoke/smoke_install.sh                   # install.sh with made-up downloads
tests/smoke/smoke_plasmawindowed.sh            # real-host load test
```

## Unit tests

The pages (`FanPage`, `ProfilesPage`, `BatteryPage`, `SensorsPage`) use an unqualified `root`, resolved via id scope. In the widget it is the `PlasmoidItem` in `main.qml`. Each `tst_*Logic.qml` recreates it as `Item { id: root }` with only the properties and functions the page touches (`configData`, `thermalData`, `powerData`, `saveConfig()`, ...). No mocking framework, no Plasma host.

`i18n()` is injected by Plasma and undefined in `qmltestrunner`. The resulting `ReferenceError: i18n is not defined` warnings are harmless. A real failure is a `FAIL!` line.

`tst_Api.qml` and `tst_SensorsPageLogic.qml` make real D-Bus calls. `run_unit_tests.sh` starts a private `dbus-daemon` (socket in `tests/.runtime/`, gitignored), points `DBUS_SYSTEM_BUS_ADDRESS` at it and runs `tests/fixtures/mock_backend.py` there (PyGObject, emulates the framewidged interface). Its settings start as `tests/fixtures/default_config.json`, which a test of the service compares with its real defaults. The widget only knows the system bus, so the real system bus and a running framewidged are never touched. Run outside the script, these tests `skip()`.

Test-only interface of the mock (`io.github.shrippen.FrameWidge.Mock`, called through `tests/qml/MockBus.js`):

- `Requests()`: log of received calls. Asserts a debounced slider drag sends one call, not one per pixel.
- `Reset()`: clears the log, resets the config to defaults.
- `RejectSaves(message)`: changes fail with this message until `Reset()`.

The service has its own tests: `cargo test` in `service/` (unit tests, and the real binary on a private bus with a fake `framework_tool`, sysfs and power-profiles-daemon).

`tst_KanteStyle.qml` checks that the `visualStyle` setting maps to `KanteStyle.kind`, `tst_KanteWidget.qml` that the Kante-styled parts load and survive switching the style. `tst_KanteAdoption.qml` checks that the pages use the Kante elements (curve editor, line chart, chips, band editor, command boxes) in the Kante styles and the platform ones in System, and that edits reach the config. `tst_SensorSeries.qml` covers the chart data shaping.

`tst_Profiles.qml` covers `js/Profiles.js`, `tst_ProfilesPage.qml` applies, saves and deletes profiles against the mock.

`tst_Popup.qml` loads the whole popup with `ServiceConfig.qml` against the mock.

`main.qml` is not unit tested. Instantiating a `PlasmoidItem` outside a Plasma containment fails with `Could not create attached properties object 'PlasmaQuick::PlasmoidAttached'`. The smoke test covers it.

## Smoke tests

`smoke_package.sh` runs static checks:

- `qmllint` errors only. Warnings are noise: standalone lint can't resolve `plasmoid`/`i18n`.
- Valid `metadata.json` and `config/main.xml`.
- Every `cfg_*` alias in `ConfigGeneral.qml` has an `<entry>` in `main.xml`.
- `kpackagetool6` accepts the package.

Installs into a scratch `XDG_DATA_HOME`.

`smoke_install.sh` runs `install.sh` with stand-ins for `curl`, `sudo`, `systemctl` and `kpackagetool6`: a wrong or missing checksum must stop it before anything runs as root.

`smoke_plasmawindowed.sh` loads the complete widget in a real applet host via `plasmawindowed`, offscreen (`QT_QPA_PLATFORM=offscreen`). It uses scratch `XDG_DATA_HOME`/`XDG_CONFIG_HOME` and never contacts a real backend. Whatever listens on the default port is what gets tested, so the offline path is covered too. It catches errors that only appear on render, such as the earlier missing `Kirigami` import.

Both scripts skip checks whose tool (`qmllint`, `kpackagetool6`, `plasmawindowed`) is missing from `PATH`, and print why. Target: a KDE Plasma 6 dev machine, not generic CI.

What only a real laptop shows is in [HARDWARE.md](HARDWARE.md), a checklist by hand before a release.
