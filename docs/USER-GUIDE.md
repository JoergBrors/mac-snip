# User guide / Benutzerhandbuch

Installation from the DMG: see the [release notes](releases/v1.3.0.md). Installation aus dem DMG: siehe
[Release-Notizen](releases/v1.3.0.md).

## English

1. Start MacSnip; the scissors icon appears in the menu bar. Grant Screen Recording and restart the app.
2. Press **⌃⌥W**, drag a rectangle, release. Paste with **⌘V**. **Esc** cancels the selection.
3. Menus and tooltips: set *Capture Delay* to 5 seconds, press ⌃⌥W, select the area, then open the menu.
   A glowing frame marks the chosen area until then. The picture is taken when the countdown ends, or at once with *Capture Now* in the countdown window, which appears outside the chosen area where possible and can be
   dragged elsewhere; MacSnip remembers the position (clicking
   it closes an open menu; to capture a menu, let the countdown run out). Press ⌃⌥W again or use *Cancel Active Capture* to abort.
4. Window capture: choose *Capture Window* and click a highlighted window.
5. Saving: enable *Save to File* and pick a folder (default `~/Pictures/MacSnip`). OneDrive and iCloud Drive
   folders can be selected like any other folder.
6. Filename placeholders: `{date} {time} {millis} {seq} {mode} {display} {width} {height}`.

If ⌃⌥W is taken by another app, choose a different shortcut under *Settings → Capture*. VoiceOver uses ⌃⌥ as
its modifier; VoiceOver users should pick another combination. On PC keyboards check that ⌥ and ⌘ are not swapped
(*System Settings → Keyboard → Keyboard Shortcuts → Modifier Keys*).

### Image history

*Settings → History*: turn on *Keep a local image history* and optionally *Also record images copied to the
clipboard*. Set the maximum number, size (never above 5 % of the disk) and age. *Image History…* in the menu opens
the browser with search, filters and the description, facts, links and recognized text of each image. If macOS asks
about pasting, allow MacSnip under *Privacy & Security → Paste from Other Apps*. Every saved image gets its own
`<name>.metadaten.json`. The preview after a capture lets you share the image or drag it into another app. A click on the share button sends
the image only; its menu also offers *with description*, *with recognized text*, *embedded metadata* (title,
description and keywords inside the PNG) and a *ZIP package* (image, text file and complete JSON), or copies the
text. Whether the receiving app shows text or keeps embedded metadata depends on that app.

## Deutsch

1. MacSnip starten; in der Menüleiste erscheint die Schere. Bildschirmaufnahme erlauben und App neu starten.
2. **⌃⌥W** drücken, Rechteck aufziehen, loslassen. Mit **⌘V** einfügen. **Esc** bricht die Auswahl ab.
3. Menüs und Tooltips: *Aufnahmeverzögerung* auf 5 Sekunden stellen, ⌃⌥W drücken, Bereich wählen, dann das Menü
   öffnen. Ein leuchtender Rahmen markiert bis dahin den Bereich.
   Aufgenommen wird nach Ablauf des Countdowns oder sofort mit *Sofort aufnehmen* im
   Countdown-Fenster, das möglichst außerhalb des Bereichs erscheint und sich verschieben lässt; MacSnip merkt
   sich die Position (der Klick schließt ein geöffnetes Menü; für Menüs den Countdown ablaufen lassen). Abbruch mit ⌃⌥W oder *Aufnahme abbrechen*.
4. Fenster: *Fenster erfassen* wählen und das hervorgehobene Fenster anklicken.
5. Speichern: *Als Datei speichern* aktivieren und Ordner wählen (Standard `~/Pictures/MacSnip`).
6. Ist ⌃⌥W belegt, unter *Einstellungen → Aufnahme* ein anderes Kürzel wählen.

### Bildverlauf

*Einstellungen → Verlauf*: *Lokalen Bildverlauf führen* einschalten, optional *Auch Bilder aus der Zwischenablage
aufnehmen*. Maximale Anzahl, Größe (nie mehr als 5 % der Festplatte) und Aufbewahrungsdauer festlegen.
*Bildverlauf…* im Menü öffnet den Browser mit Suche, Filtern sowie Beschreibung, Fakten, Links und erkanntem Text
je Bild. Fragt macOS wegen des Einsetzens nach, MacSnip unter *Datenschutz & Sicherheit → Aus anderen Apps
einsetzen* erlauben. Jedes gespeicherte Bild erhält eine eigene
`<Name>.metadaten.json`. Aus der Vorschau nach der Aufnahme lässt sich das Bild teilen oder in ein anderes
Programm ziehen. Ein Klick auf das Teilen-Symbol sendet nur das Bild; das Menü bietet zusätzlich *mit
Beschreibung*, *mit erkanntem Text*, *eingebettete Metadaten* (Titel, Beschreibung und Schlagwörter im PNG) und ein
*ZIP-Paket* (Bild, Textdatei, vollständige JSON) oder kopiert den Text. Ob das Zielprogramm den Text anzeigt oder
eingebettete Metadaten behält, hängt von diesem Programm ab.
