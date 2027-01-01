# Changelog

## [Unreleased]

### English

The widget tells you what you would otherwise miss: a hot CPU, a new version, a change the service refused. The battery can be charged full once without touching your limit.

#### New
- The Power tab is now "Profiles": save fan settings, power profile and charge limit under one name and switch all three with one click. The power profile choice stays below. Needs the new service.
- "Charge full once" on the Battery tab charges to 100 % this time, for example before a trip. Then your charge limit applies again, also after unplugging, waking from sleep, a restart or a crash. Needs the new service.
- Settings per fan (Framework 16): on the Fan tab choose a fan and give it a duty or a curve of its own; without one it follows the settings for all fans.
- "Measure speeds" on the Fan tab runs the fans through five duties and then shows the speed beside the duty you set. If you close it, the laptop gets hot or the widget crashes, your own fan settings apply again. Needs the new service.
- New Sensors tab: temperatures with a time axis, fan speeds below it, and a list with readable names, lowest, highest and current value; click a sensor to hide its line, pick 1, 5 or 30 minutes. The widget remembers both and the tab you used last.
- Right-click menu: fan mode, your curve presets and "Charge full once" without opening the popup. The tooltip names the fan mode.
- The Battery tab shows how long the battery lasts, and while charging how long until your charge limit.
- Heat guard for a manual fan duty: from 90 °C the laptop controls its fans itself, below 80 °C your duty applies again; the popup says so. Until now the fans stayed at 0 % even at 99 °C if you had set that. Below 20 % the Fan tab warns. 100 % stays as it is. Needs the new service.
- A notification when the CPU stays above a temperature you set for longer than you set (settings, "Heat warning", off by default). It comes once until the CPU has cooled down again.
- The popup tells you when a newer FrameWidge is out, with a link to what is new. It asks at most once a day and sends nothing about you; switch it off in the settings. The KDE Store package leaves it to Discover.
- The Fan tab is reordered: curve presets at the top in every mode, choosing one loads it, and the running one is marked "active". A deleted preset can be restored for 8 seconds; rarely used settings are under "Advanced".

#### Improved
- `install.sh` checks the programs it downloads: the service against the release's `SHA256SUMS`, `framework_tool` (if you have none; now the fixed version 0.6.6) against Framework's file. A wrong checksum stops it before anything is installed.

#### Fixed
- In the Kante style Save and Cancel in the fan preset dialog work with the mouse; only the keyboard did.
- On Intel laptops the temperature in the tray, the tooltip and the popup's header is the CPU's. It was the battery's, the first sensor in the list.
- With several fans (Framework 16) the tray, the tooltip and the Fan tab show the fastest one, no longer only the first. A fan standing still reads 0 RPM instead of nothing.
- Long sensor names, such as the four of a Framework 13 AMD, no longer push the Sensors and Fan tabs past the popup's edge; the check boxes wrap.
- A manual duty of 0 % is shown as 0 %. The Fan tab showed 50 % and would have set it with the next change.
- A fan whose own setting is removed, with none for all fans, goes back to the laptop's control. It stayed at its last speed.
- Clearing the charge threshold of the charge rate limit works; the service kept the old value.
- A slider or curve you keep dragging no longer jumps back to the value saved just before, losing your last change.
- When the service refuses a change (no permission, an invalid value), the popup says so and shows the values that are really in effect. Until now the control stayed on a value that was never set.
- The curve editor (System style) draws the curve to 0 % at 0 °C and 100 % at 100 °C, as the service runs it. Past the last point the marker showed too little: 80 % where the fan ran at 90 %.
- A sensor has the same color on the Sensors and the Fan tab (System style).
- The temperature dots in the popup's header and on the tray icon follow the color bands you set for the tray. At 82 °C the tray number was red and the dot in the popup yellow. With the default bands the dots turn yellow above 60 °C (was 70) and red above 80 °C (was 85). With "Icon only" the settings show the temperature bands too.
- The website in the widget's About page is FrameWidge's own, no longer that of framework-control.
- The tray value stays current with the popup closed, read every 10 seconds. It stood still; switch this off on the General settings page (before: "Debug" on System Info).
- The marker on the fan curve shows the sensor the service goes by when none is chosen or the chosen ones are gone: the hottest one, not the CPU's.
- A fan curve preset of a Plasma Activity is loaded when you change to that Activity, also with the popup never opened. Logging in no longer replaces your settings with it.
- The Battery tab says why nothing flows on AC ("Not charging, limit reached", "Full") instead of "-0.00 W". A value that cannot be read shows "—".
- Deselecting all sensors on the Sensors tab stays that way; all came back after a moment.
- Tab and Shift+Tab leave the fan curve editor after the last and before the first point.
- Kante styles: the title "FrameWidge" and the headings on the Battery tab are no longer cut off.

### Deutsch

Das Widget meldet, was dir sonst entgeht: eine heiße CPU, eine neue Version, eine Änderung, die der Dienst abgelehnt hat. Der Akku lässt sich einmal voll laden, ohne die Ladegrenze anzufassen.

#### Neu
- Aus der Seite Energie wird „Profile“: Lüfter, Energieprofil und Ladegrenze unter einem Namen speichern und mit einem Klick alle drei umstellen. Die Wahl des Energieprofils bleibt darunter. Braucht den neuen Dienst.
- „Einmal voll laden“ auf der Akkuseite lädt dieses eine Mal bis 100 %, etwa vor einer Reise. Danach gilt wieder deine Ladegrenze, auch nach dem Abziehen, dem Aufwachen aus dem Ruhezustand, einem Neustart oder einem Absturz. Braucht den neuen Dienst.
- Einstellungen je Lüfter (Framework 16): Auf der Seite Lüfter einen Lüfter wählen und ihm eine eigene Leistung oder Kurve geben; ohne sie folgt er den Einstellungen für alle.
- „Drehzahlen messen“ auf der Seite Lüfter fährt die Lüfter durch fünf Stufen und zeigt danach neben der eingestellten Leistung die Drehzahl. Schließt du das Fenster, wird der Laptop heiß oder stürzt das Widget ab, gelten wieder deine Lüftereinstellungen. Braucht den neuen Dienst.
- Neue Seite Sensoren: Temperaturen mit Zeitachse, darunter die Drehzahlen, und eine Liste mit lesbaren Namen, niedrigstem, höchstem und aktuellem Wert; ein Klick auf einen Sensor blendet seine Linie aus, Zeitraum 1, 5 oder 30 Minuten. Das Widget merkt sich beides und die zuletzt benutzte Seite.
- Rechtsklick-Menü: Lüftermodus, deine Kurven-Presets und „Einmal voll laden“, ohne das Popup zu öffnen. Der Tooltip nennt den Lüftermodus.
- Die Akkuseite zeigt, wie lange der Akku noch reicht, und beim Laden, wie lange es bis zu deinem Ladelimit dauert.
- Hitzeschutz bei fester Lüfterleistung: Ab 90 °C regelt der Laptop seine Lüfter selbst, unter 80 °C gilt wieder deine Leistung; das Popup sagt es. Bisher blieben die Lüfter auch bei 99 °C auf 0 %, wenn das so eingestellt war. Unter 20 % warnt die Seite Lüfter. 100 % bleiben, wie sie sind. Braucht den neuen Dienst.
- Eine Benachrichtigung, wenn die CPU länger als eingestellt heißer als eingestellt ist (Einstellungen, „Hitzewarnung“, voreingestellt aus). Sie kommt einmal, bis die CPU wieder abgekühlt ist.
- Das Popup sagt, wenn es ein neueres FrameWidge gibt, mit Link zu den Neuerungen. Es fragt höchstens einmal am Tag und sendet nichts über dich; abschaltbar in den Einstellungen. Beim Paket aus dem KDE Store meldet das Discover.
- Die Seite Lüfter ist neu geordnet: Kurven-Presets stehen in jedem Modus ganz oben, Auswählen lädt sofort, und das laufende ist als „aktiv“ markiert. Ein gelöschtes Preset lässt sich 8 Sekunden lang zurückholen; selten Gebrauchtes steht unter „Erweitert“.

#### Verbessert
- `install.sh` prüft die Programme, die es lädt: den Dienst gegen die `SHA256SUMS` des Releases, `framework_tool` (falls noch keins da ist; jetzt fest Version 0.6.6) gegen die Datei von Framework. Eine falsche Prüfsumme bricht ab, bevor etwas installiert wird.

#### Behoben
- Im Kante-Stil lassen sich Speichern und Abbrechen im Dialog für Lüfter-Presets anklicken; bisher ging nur die Tastatur.
- Auf Intel-Geräten ist die Temperatur in Leiste, Tooltip und Kopfzeile des Popups die der CPU. Es war die des Akkus, des ersten Sensors in der Liste.
- Bei mehreren Lüftern (Framework 16) zeigen Leiste, Tooltip und die Seite Lüfter den schnellsten, nicht mehr nur den ersten. Ein stehender Lüfter steht als 0 U/min da statt gar nicht.
- Lange Sensornamen, etwa die vier eines Framework 13 AMD, schieben die Seiten Sensoren und Lüfter nicht mehr über den Rand des Popups; die Kästchen brechen um.
- Eine manuelle Leistung von 0 % steht als 0 % da. Die Seite Lüfter zeigte 50 % und hätte sie mit der nächsten Änderung gesetzt.
- Ein Lüfter, dessen eigene Einstellung entfällt, ohne dass es eine für alle gibt, geht an die Steuerung des Laptops zurück. Er blieb bei seiner letzten Leistung stehen.
- Die Ladeschwelle der Laderate lässt sich löschen; der Dienst behielt den alten Wert.
- Ein Regler oder eine Kurve, die du weiter ziehst, springt nicht mehr auf den eben gespeicherten Wert zurück; die letzte Änderung ging dabei verloren.
- Lehnt der Dienst eine Änderung ab (keine Berechtigung, ungültiger Wert), sagt das Popup es und zeigt wieder die Werte, die wirklich gelten. Bisher blieb der Regler auf einem Wert stehen, der nie gesetzt wurde.
- Der Kurveneditor (Stil System) zeichnet die Kurve bis 0 % bei 0 °C und 100 % bei 100 °C, so wie der Dienst sie fährt. Hinter dem letzten Punkt zeigte die Markierung zu wenig: 80 %, wo der Lüfter mit 90 % lief.
- Ein Sensor hat auf den Seiten Sensoren und Lüfter dieselbe Farbe (Stil System).
- Die Temperaturpunkte in der Kopfzeile des Popups und auf dem Leistensymbol folgen den Farbstufen, die du für die Leiste einstellst. Bei 82 °C war die Zahl in der Leiste rot und der Punkt im Popup gelb. Mit den Vorgaben werden die Punkte über 60 °C gelb (bisher 70) und über 80 °C rot (bisher 85). Auch bei „Nur Symbol“ zeigen die Einstellungen die Temperaturstufen.
- Die Webseite in den Widget-Infos ist die von FrameWidge, nicht mehr die von framework-control.
- Der Wert in der Leiste bleibt auch bei geschlossenem Popup aktuell, alle 10 Sekunden gelesen. Er blieb stehen; abschaltbar auf der Einstellungsseite „Allgemein“ (bisher „Debug“ unter Systeminfo).
- Die Markierung auf der Lüfterkurve zeigt den Sensor, nach dem sich der Dienst richtet, wenn keiner gewählt ist oder die gewählten fehlen: den heißesten, nicht den der CPU.
- Das Lüfterkurven-Preset einer Plasma-Aktivität wird beim Wechsel zu ihr geladen, auch wenn das Popup nie offen war. Beim Anmelden ersetzt es deine Einstellungen nicht mehr.
- Die Akkuseite sagt, warum am Netz nichts fließt („Lädt nicht, Limit erreicht“, „Voll“), statt „-0.00 W“. Nicht lesbare Werte stehen als „—“ da.
- Alle Sensoren auf der Seite Sensoren abzuwählen bleibt dabei; nach einem Moment waren wieder alle gewählt.
- Tab und Umschalt+Tab verlassen den Kurveneditor hinter dem letzten und vor dem ersten Punkt.
- Kante-Stile: Der Titel „FrameWidge“ und die Überschriften der Akkuseite werden nicht mehr abgeschnitten.

## [1.4.1] — 2026-11-09

### English

Two leftovers of the polling work in 1.4: the service counts the fans once instead of every half second, and a clock set back no longer brings back the load of the full history.

#### Improved
- With a manual duty per fan the service read the temperatures every half second only to count the fans; now it counts them once. Without the kernel's EC driver (Linux before 6.11) each of those readings was a `framework_tool` call.

#### Fixed
- After the system clock was set back (for example dual boot with the hardware clock in local time), the service sent the readings now stamped in the future again with every update of the Sensors tab, until the clock caught up; the chart ignored them, but much of the old load was back. The service now drops them.

All changes: https://github.com/shrippen/FrameWidge/compare/1.4...1.4.1

### Deutsch

Zwei Reste der Abfrage-Arbeit aus 1.4: Der Dienst zählt die Lüfter einmal statt jede halbe Sekunde, und eine zurückgestellte Uhr bringt die Last des ganzen Verlaufs nicht mehr zurück.

#### Verbessert
- Bei fester Leistung je Lüfter las der Dienst die Temperaturen jede halbe Sekunde, nur um die Lüfter zu zählen; jetzt zählt er sie einmal. Ohne den EC-Treiber des Kernels (Linux vor 6.11) war jede dieser Messungen ein Aufruf von `framework_tool`.

#### Behoben
- Nach einer zurückgestellten Systemuhr (etwa bei Dual-Boot mit der Hardware-Uhr in Ortszeit) schickte der Dienst die Messwerte, die jetzt in der Zukunft liegen, bei jeder Aktualisierung des Sensoren-Tabs erneut, bis die Uhr sie eingeholt hatte; das Diagramm überging sie, aber ein Großteil der alten Last war zurück. Jetzt verwirft der Dienst sie.

## [1.4] — 2026-11-09

### English

The popup asks the service for less and the service asks the embedded controller less often.

#### Improved
- The Sensors tab loads only the shown time range, then only new readings, instead of the whole 30-minute history every 2 seconds; other tabs load none.
- Without the kernel's EC driver (Linux before 6.11) the service reads temperatures through `framework_tool` only when the fan curve or the history needs them.
- The charge limit is read from the embedded controller once a minute instead of every 5 seconds while the popup is open.

#### Note
- Update the service together with the widget (the install one-liner does both). A widget newer than its service shows "Service Out of Date" with the update command instead of its pages.

All changes: https://github.com/shrippen/FrameWidge/compare/1.3...1.4

### Deutsch

Das Popup holt weniger vom Dienst, und der Dienst fragt den Embedded Controller seltener.

#### Verbessert
- Der Sensoren-Tab lädt nur den gezeigten Zeitraum, danach nur neue Messwerte, statt alle 2 Sekunden den ganzen 30-Minuten-Verlauf; die anderen Tabs laden keinen.
- Ohne den EC-Treiber des Kernels (Linux vor 6.11) liest der Dienst die Temperaturen über `framework_tool` nur, wenn Lüfterkurve oder Verlauf sie brauchen.
- Das Ladelimit liest der Dienst bei offenem Popup einmal pro Minute statt alle 5 Sekunden aus dem Embedded Controller.

#### Hinweis
- Dienst und Widget zusammen aktualisieren (der Install-Einzeiler macht beides). Ein Widget, das neuer ist als sein Dienst, zeigt „Dienst veraltet“ mit dem Update-Befehl statt seiner Seiten.

## [1.3] — 2026-10-18

### English

FrameWidge brings its own service, framewidged, instead of depending on framework-control, whose 0.5.5 had moved the fan settings out of reach. The widget talks to it over D-Bus, the Power tab switches the system power profile, and the popup can take the Kante look.

#### New
- Own service `framewidged` (Rust): fan curve and manual duty (also per fan), charge limit and charge rate, sensor history. It reads sensors and battery from the kernel and writes to the embedded controller through Framework's `framework_tool`.
- The widget talks to the service over the system bus; changing settings is checked by polkit (free for the person at the laptop, an admin password for anyone else).
- Power tab: the system power profile (Power Saver, Balanced, Performance) through power-profiles-daemon or tuned-ppd, the same setting as Plasma's battery applet.
- Fan curve presets live in the service and can switch on by themselves when the laptop is plugged in or unplugged, also with the widget closed.
- Style setting for the popup: System (default), Kante or Kante Light. The Kante styles draw the fan curve, the sensor chart with hover read-out and legend, the tray colour bands and the install commands with Kante's own elements.
- German translation of the widget.

#### Improved
- When the service stops or crashes, the fans go back to the firmware's own curve; so they do when a curve has no temperature to follow, until readings return.
- No tab scrolls at the default popup size: the popup is taller and each tab scrolls by its own height; the sensor choice and time range show without scrolling.
- Sensors carry the names of the current `framework_tool` (0.6.6), such as `cpu@4c` and `APU Fan`.
- Sensor line colours in the System style are spread evenly; CPU and Battery no longer share one colour.
- `uninstall.sh` offers to remove the service too.

#### Fixed
- Fan curve: switching the separate down rate off took no effect; the old rate stayed.
- The Fan page fits the popup: hysteresis, rate limits and poll interval stack one per row on narrow popups instead of clipping the curve editor.
- System curve editor: marker captions move left of the guide when a point's handle would cover them.

#### Note
- `install.sh` installs `framewidged` with its D-Bus policy and polkit action, and `framework_tool` if missing, and stops and disables framework-control. On its first start framewidged takes over `/etc/framework-control/config.json` (fan settings of the active profile, calibration of the first fan, battery, telemetry); presets saved with 1.2 and fan curves with the old sensor names are moved over once.
- Needs Plasma 6.1 or newer. The service port setting and the web UI link are gone.
- The separate AC and battery settings for governor, EPP, frequency limits, TDP and thermal limit are gone: they fought with the power profile daemon over the same files.
- Kante's line chart has no time axis yet; the hover read-out shows the time.

All changes: https://github.com/shrippen/FrameWidge/compare/1.2...1.3

### Deutsch

FrameWidge bringt seinen eigenen Dienst mit, framewidged, statt von framework-control abzuhängen, dessen Version 0.5.5 die Lüftereinstellungen unerreichbar gemacht hatte. Das Widget spricht über D-Bus mit ihm, der Energie-Tab schaltet das Energieprofil des Systems, und das Fenster kann das Kante-Aussehen annehmen.

#### Neu
- Eigener Dienst `framewidged` (Rust): Lüfterkurve und feste Drehzahl (auch je Lüfter), Ladegrenze und Laderate, Sensorverlauf. Er liest Sensoren und Akku aus dem Kernel und schreibt über Frameworks `framework_tool` in den Embedded Controller.
- Das Widget spricht über den Systembus mit dem Dienst; Änderungen prüft polkit (frei für die Person am Laptop, ein Admin-Passwort für alle anderen).
- Energie-Tab: das Energieprofil des Systems (Energiesparen, Ausgewogen, Leistung) über power-profiles-daemon oder tuned-ppd, dieselbe Einstellung wie im Akku-Applet von Plasma.
- Lüfterkurven-Presets liegen im Dienst und können sich beim Ein- oder Ausstecken des Netzteils selbst einschalten, auch bei geschlossenem Widget.
- Stil-Einstellung für das Fenster: System (Standard), Kante oder Kante Light. Die Kante-Stile zeichnen Lüfterkurve, Sensordiagramm mit Anzeige beim Überfahren und Legende, die Farbbänder des Tray-Symbols und die Installationsbefehle mit Kantes eigenen Elementen.
- Deutsche Übersetzung des Widgets.

#### Verbessert
- Stoppt oder stürzt der Dienst ab, kehren die Lüfter zur eigenen Kurve der Firmware zurück; ebenso, wenn eine Kurve keine Temperatur zum Folgen hat, bis wieder Messwerte kommen.
- Bei der Standardgröße scrollt kein Tab: Das Fenster ist höher, und jeder Tab scrollt nach seiner eigenen Höhe; Sensorwahl und Zeitraum stehen ohne Scrollen da.
- Sensoren tragen die Namen des aktuellen `framework_tool` (0.6.6), etwa `cpu@4c` und `APU Fan`.
- Die Linienfarben der Sensoren im System-Stil sind gleichmäßig verteilt; CPU und Akku teilen sich keine Farbe mehr.
- `uninstall.sh` bietet an, auch den Dienst zu entfernen.

#### Behoben
- Lüfterkurve: Das Ausschalten der eigenen Abwärtsrate wirkte nicht; die alte Rate blieb.
- Die Lüfterseite passt ins Fenster: Hysterese, Ratengrenzen und Abfrageintervall stehen in schmalen Fenstern je in einer Zeile, statt den Kurveneditor abzuschneiden.
- Kurveneditor im System-Stil: Die Beschriftungen der Markierungen rücken links neben die Hilfslinie, wenn der Griff eines Punkts sie verdecken würde.

#### Hinweis
- `install.sh` installiert `framewidged` mit seiner D-Bus-Richtlinie und polkit-Aktion und, falls es fehlt, `framework_tool`, und stoppt und deaktiviert framework-control. Beim ersten Start übernimmt framewidged `/etc/framework-control/config.json` (Lüftereinstellungen des aktiven Profils, Kalibrierung des ersten Lüfters, Akku, Telemetrie); mit 1.2 gespeicherte Presets und Lüfterkurven mit den alten Sensornamen werden einmal übernommen.
- Braucht Plasma 6.1 oder neuer. Die Einstellung für den Dienst-Port und der Link zur Web-Oberfläche entfallen.
- Die getrennten Netz- und Akku-Einstellungen für Governor, EPP, Frequenzgrenzen, TDP und Temperaturgrenze entfallen: Sie stritten mit dem Energieprofil-Dienst um dieselben Dateien.
- Das Liniendiagramm von Kante hat noch keine Zeitachse; die Anzeige beim Überfahren zeigt die Uhrzeit.

## [1.2] — 2026-09-20

### English

A new logo.

#### Improved
- The tray uses a monochrome logo that follows the panel's text colour; the app icon uses the variant with the colour accent.

All changes: https://github.com/shrippen/FrameWidge/compare/1.1...1.2

### Deutsch

Ein neues Logo.

#### Verbessert
- Das Tray-Symbol nutzt ein einfarbiges Logo, das der Textfarbe des Panels folgt; das App-Symbol die Variante mit Farbakzent.

## [1.1] — 2026-09-20

### English

The tray shows its values from the start, and FrameWidge is in the KDE Store.

#### Fixed
- The tray overlay (temperature, RPM or charge) loads its data at startup instead of staying empty until the popup is opened for the first time.

#### Note
- The widget is available in the KDE Store; its description points to the install script, which also sets up the backend.

All changes: https://github.com/shrippen/FrameWidge/compare/1.0...1.1

### Deutsch

Das Tray-Symbol zeigt seine Werte von Anfang an, und FrameWidge ist im KDE Store.

#### Behoben
- Die Anzeige auf dem Tray-Symbol (Temperatur, Drehzahl oder Ladestand) lädt ihre Daten beim Start, statt leer zu bleiben, bis das Fenster zum ersten Mal geöffnet wird.

#### Hinweis
- Das Widget gibt es im KDE Store; seine Beschreibung verweist auf das Installationsskript, das auch das Backend einrichtet.

## [1.0] — 2026-09-19

### English

The first release of FrameWidge, a KDE Plasma 6 tray widget for Framework laptops on top of the framework-control backend.

#### New
- Fan control: auto, manual duty, a drag-and-drop curve editor, hysteresis, rate limits, per-fan overrides (Framework 16) and a calibration wizard.
- Sensors: live temperature graphs with a sensor choice and an adjustable time window.
- Power: AC and battery profiles, EPP, governor, frequency limits, TDP and thermal controls, as far as the hardware offers them.
- Battery: charge and discharge power, health, cycles, charge limit (25–100 %) and a charge rate limit.
- Tray: temperature, RPM or charge on the icon, and a tooltip with live values.
- A setup guide when the backend is missing or stopped.

### Deutsch

Die erste Version von FrameWidge, einem Tray-Widget für KDE Plasma 6 auf Framework-Laptops, auf dem Backend framework-control.

#### Neu
- Lüftersteuerung: automatisch, feste Drehzahl, ein Kurveneditor zum Ziehen, Hysterese, Ratengrenzen, Einstellungen je Lüfter (Framework 16) und ein Kalibrierungsassistent.
- Sensoren: Temperaturverläufe in Echtzeit mit Sensorwahl und einstellbarem Zeitfenster.
- Energie: Profile für Netz und Akku, EPP, Governor, Frequenzgrenzen, TDP und Temperaturgrenzen, soweit die Hardware sie bietet.
- Akku: Lade- und Entladeleistung, Zustand, Zyklen, Ladegrenze (25–100 %) und eine Begrenzung der Laderate.
- Tray: Temperatur, Drehzahl oder Ladestand auf dem Symbol und ein Tooltip mit aktuellen Werten.
- Eine Einrichtungshilfe, wenn das Backend fehlt oder gestoppt ist.
