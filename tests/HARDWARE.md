# Prüfliste am echten Laptop

Die Tests laufen gegen Attrappen. Was nur ein echtes Framework zeigt, prüfst du vor dem Release von Hand. Dauer: etwa 20 Minuten, dazu einmal voll laden.

Vorbereiten: Dienst und Widget aus dem Branch einrichten (README, „Update“). Den Stand des Laptops zeigt `sudo framework_tool --charge-limit` (von `install.sh` eingerichtet: `sudo /usr/local/lib/framewidge/framework_tool …`), die Meldungen des Dienstes `journalctl -u framewidged -f`.

## Lüfter gehen immer an die Firmware zurück

- [ ] Seite Lüfter: fest auf 60 % stellen, der Lüfter wird hörbar schneller. Dann `sudo systemctl stop framewidged`: Er regelt sich wieder selbst.
- [ ] `sudo systemctl start framewidged`, wieder 60 %, dann `sudo systemctl kill -s KILL framewidged`: Nach etwa 5 Sekunden läuft der Dienst wieder mit 60 %. Dazwischen regelt der Laptop.
- [ ] Zurück auf „Automatisch“ stellen.

## Einmal voll laden (Grenze 80 %, Netzteil angeschlossen)

- [ ] „Einmal voll laden“: `framework_tool` zeigt 100 %, der Akku lädt über 80 %.
- [ ] Netzteil abziehen: Es zeigt wieder 80 %. Einstecken: bleibt bei 80 %.
- [ ] Wieder „Einmal voll laden“, dann `sudo systemctl stop framewidged`: 80 %. Dienst wieder starten.
- [ ] Wieder „Einmal voll laden“, dann den Laptop neu starten: 80 %.
- [ ] Wieder „Einmal voll laden“, Deckel zu, eine Minute warten, Deckel auf: 80 %.
- [ ] Einmal bis zum Ende laden: Meldet der Akku 100 % und zeigt `framework_tool` danach 80 %? Bleibt er bei 99 % stehen, endet es erst nach 24 Stunden; dann bitte melden.

## Laderate

- [ ] Grenze 0,5 C mit Schwelle 80 % setzen, dann die Schwelle löschen. Lädt er auch unter 80 % langsamer? Offen ist, ob der Laptop die alte Schwelle vergisst.

## Anzeige und Meldungen

- [ ] Hitzewarnung einschalten, Grenze 50 °C, Dauer 10 s, Popup zu, den Laptop belasten: genau eine Benachrichtigung.
- [ ] Intel-Gerät: Die Temperatur in der Leiste passt zu `sudo framework_tool --thermal`, Zeile `peci-temp` oder `PECI`.
- [ ] Framework 16: Leiste und Tooltip zeigen den schnelleren der beiden Lüfter.

## install.sh

- [ ] Nach dem Release auf einem Rechner ohne `framework_tool`: Das Skript läuft ohne Warnung zu Prüfsummen durch. Version 0.6.6 von `framework_tool` erkennt das Modell.
