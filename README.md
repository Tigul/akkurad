# Akkurad

iPhone-App mit Widget für Akku und Kilometer des Tenways CGO600 Pro. Sie liest direkt per Bluetooth, ohne Konto und ohne Server.

**Stand:** erste Version. Das Protokoll ist getestet, App und Widget sind noch nicht mit Xcode gebaut und nicht am Rad erprobt.

## 1. Rad prüfen

Rad einschalten, Tenways-App schließen, dann am Laptop:

```
pip install bleak
python tools/radtest.py
```

Steht am Ende „Klappt“ mit Akku und Kilometern, lohnt sich der nächste Schritt.

## 2. App bauen

1. Diesen Ordner in ein GitHub-Repository mit dem Branch `main` pushen.
2. Unter *Actions → App bauen* auf den Lauf warten.
3. Das Artefakt `Akkurad` herunterladen und entpacken. Darin liegt `Akkurad.ipa`.

Mit einem Mac geht es auch direkt: `brew install xcodegen && xcodegen generate`, dann `Akkurad.xcodeproj` öffnen.

## 3. Installieren

`Akkurad.ipa` in SideStore öffnen. Fragt SideStore nach App-Erweiterungen, müssen sie erhalten bleiben: Das Widget ist eine.

Danach in der App das Rad suchen und auswählen, dann das Widget zum Home- oder Sperrbildschirm hinzufügen.

## Gut zu wissen

- Meldet das Rad keine Reichweite, schätzt die App sie aus dem Verbrauch der letzten 30 km. Dafür braucht sie mindestens 5 km und 5 % Akku.
- In der App kannst du ein Foto deines Rads wählen. Es ersetzt die Zeichnung in der App und im mittleren Widget.
- Werte kommen nur, solange das Rad eingeschaltet und in Reichweite ist. Danach zeigt das Widget den letzten Stand mit Uhrzeit.
- Während der Fahrt frischt die App das Widget höchstens alle 10 Minuten auf und einmal am Ende. iOS begrenzt das.
- Das Rad verbindet sich immer nur mit einer App. Für die Tenways-App „Automatisch verbinden“ ausschalten.
- Wird die App im App-Umschalter weggewischt, verbindet sie sich erst nach dem nächsten Öffnen wieder.

## Aufbau

| Ordner | Inhalt |
|---|---|
| `Packages/RadProtokoll` | Protokoll und Verbindungslogik, mit Tests |
| `App` | Bluetooth und Oberfläche |
| `Widget` | Home- und Sperrbildschirm |
| `Shared` | gemeinsamer Speicher, Formatierung |
| `tools/radtest.py` | Test am Laptop |
