# Prüfliste am echten Laptop

Die Tests laufen gegen Attrappen. Was nur ein echtes Framework zeigt, prüfst du vor dem Release von Hand. Dauer: etwa 35 Minuten, dazu einmal voll laden.

Vorbereiten: Dienst und Widget aus dem Branch einrichten (README, „Update“). Den Stand des Laptops zeigt `sudo framework_tool --charge-limit` (von `install.sh` eingerichtet: `sudo /usr/local/lib/framewidge/framework_tool …`), die Meldungen des Dienstes `journalctl -u framewidged -f`.

## Lüfter gehen immer an die Firmware zurück

- [ ] Seite Lüfter: fest auf 60 % stellen, der Lüfter wird hörbar schneller. Dann `sudo systemctl stop framewidged`: Er regelt sich wieder selbst.
- [ ] `sudo systemctl start framewidged`, wieder 60 %, dann `sudo systemctl kill -s KILL framewidged`: Nach etwa 5 Sekunden läuft der Dienst wieder mit 60 %. Dazwischen regelt der Laptop.
- [ ] Zurück auf „Automatisch“ stellen.

## Hitzeschutz

- [ ] „Manuell“, 15 %: Unter dem Regler steht eine Warnung. Den Laptop voll belasten und danebenbleiben: Ab 90 °C (Seite Sensoren, heißester Wert) sagt das Popup, dass der Laptop die Lüfter regelt, und sie werden schneller. Wird er dabei nicht heiß genug, diesen Punkt offen lassen.
- [ ] Last beenden: Unter 80 °C laufen sie wieder mit 15 %, der Hinweis verschwindet. Zurück auf „Automatisch“.

## Drehzahlen messen (Framework 13 und 16, je einmal)

Netzteil angeschlossen, Laptop im Leerlauf. Vorher auf der Seite Lüfter fest 45 % einstellen.

- [ ] „Drehzahlen messen …“, „Kalibrierung starten“: Erst laut, dann stufenweise leiser, nach höchstens einer Minute schließt sich das Fenster. Die Lüfter laufen wieder mit 45 %, daneben steht die Drehzahl. Sie passt zu `sudo framework_tool --thermal` (auf etwa 10 %).
- [ ] Noch einmal starten und bei 20 % genau zuhören: Bleibt ein Lüfter stehen oder läuft er immer wieder an? Bitte melden.
- [ ] Starten, nach 10 Sekunden „Abbrechen“: Nach etwa einer Sekunde wieder 45 %.
- [ ] Starten, dann neben das Popup klicken: ebenso.
- [ ] Starten, dann `kquitapp6 plasmashell` (danach `kstart plasmashell`): Nach etwa 6 Sekunden wieder 45 %.
- [ ] Starten, dann `sudo systemctl kill -s KILL framewidged`: Der Laptop regelt selbst, nach etwa 5 Sekunden gelten wieder 45 %. Das Widget meldet den Abbruch.

## Einstellungen je Lüfter (Framework 16)

- [ ] „Manuell“, alle auf 40 %. Zweiten Lüfter wählen, „Eigene Einstellungen“, 80 %: Nur dieser wird schneller. Ist es der, den das Widget nennt (links oder rechts)?
- [ ] Haken wieder weg: Er läuft wieder mit 40 %.
- [ ] „Kurve“: dem ersten Lüfter eine eigene Kurve geben, die bei jeder Temperatur höher liegt. Unter Last dreht er schneller als der andere.
- [ ] Auf „Automatisch“: Beide regelt der Laptop.
- [ ] Framework 13: Die Auswahl der Lüfter erscheint nicht.

## Einmal voll laden (Grenze 80 %, Netzteil angeschlossen)

- [ ] „Einmal voll laden“: `framework_tool` zeigt 100 %, der Akku lädt über 80 %.
- [ ] Netzteil abziehen: Es zeigt wieder 80 %. Einstecken: bleibt bei 80 %.
- [ ] Wieder „Einmal voll laden“, dann `sudo systemctl stop framewidged`: 80 %. Dienst wieder starten.
- [ ] Wieder „Einmal voll laden“, dann den Laptop neu starten: 80 %.
- [ ] Wieder „Einmal voll laden“, Deckel zu, eine Minute warten, Deckel auf: 80 %.
- [ ] Einmal bis zum Ende laden: Meldet der Akku 100 % und zeigt `framework_tool` danach 80 %? Bleibt er bei 99 % stehen, endet es erst nach 24 Stunden; dann bitte melden.

## Profile

- [ ] Seite Profile: „Automatisch“, Ausgeglichen, Grenze 100 % als Profil speichern. Dann feste 60 %, Energie sparen, Grenze 80 % einstellen, als zweites speichern. Das erste anwenden, dann das zweite: Lüfter, Energieprofil (Plasmas Akku-Applet) und `framework_tool --charge-limit` passen jedes Mal, „aktiv“ steht beim angewendeten.

## Laderate

- [ ] Grenze 0,5 C mit Schwelle 80 % setzen, dann die Schwelle löschen. Lädt er auch unter 80 % langsamer? Offen ist, ob der Laptop die alte Schwelle vergisst.

## Anzeige und Meldungen

- [ ] Hitzewarnung einschalten, Grenze 50 °C, Dauer 10 s, Popup zu, den Laptop belasten: genau eine Benachrichtigung.
- [ ] Intel-Gerät: Die Temperatur in der Leiste passt zu `sudo framework_tool --thermal`, Zeile `peci-temp` oder `PECI`.
- [ ] Framework 16: Leiste und Tooltip zeigen den schnelleren der beiden Lüfter.

## install.sh

- [ ] Nach dem Release auf einem Rechner ohne `framework_tool`: Das Skript läuft ohne Warnung zu Prüfsummen durch. Version 0.6.6 von `framework_tool` erkennt das Modell.
