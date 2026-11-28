# User guide / Benutzerhandbuch

Installation: see the [release notes](releases/v1.3.0.md). Installation: siehe
[Release-Notizen](releases/v1.3.0.md).

[English](#english) · [Deutsch](#deutsch)

## English

### First steps

Start MacSnip; the scissors icon appears in the menu bar. Grant Screen Recording and restart the app.

### Shortcuts

| Shortcut | Function |
| --- | --- |
| ⌃⌥W | Capture region (or the default mode set under *Settings → Capture*) |
| ⌃⌥E | Capture window |
| ⌃⌥R | Capture the screen under the pointer |
| ⌃⌥A | Capture all screens |
| ⌃⌥T | Delayed capture: your default delay, or 5 seconds |
| ⌃⌥D | Repeat last capture |
| ⌃⌥H | Open image history |
| ⌃⌥F | Smart image search |
| ⌃⌥O | Extract text from the screen |
| ⌃⌥I | Capture and analyze with AI |
| ⌃⌥V | Analyze the image on the clipboard |

*Settings → Shortcuts* changes, disables or resets each one. A capture shortcut pressed during a capture cancels it.
VoiceOver uses ⌃⌥ as its modifier: choose other combinations then. On PC keyboards check that ⌥ and ⌘ are not
swapped (*System Settings → Keyboard → Keyboard Shortcuts → Modifier Keys*).

### Capturing

Press ⌃⌥W, drag a rectangle, release, paste with ⌘V. **Esc** cancels the selection. For a window, press ⌃⌥E and
click the highlighted window.

### Delayed capture (menus and tooltips)

Press ⌃⌥T (or set *Capture Delay* and press ⌃⌥W), select the area, then open the menu. A glowing frame marks the
area; the picture is taken when the countdown ends. The countdown window appears outside the area where possible,
can be dragged and keeps its position. *Capture Now* takes the picture at once, *Cancel* aborts; clicking the window
closes an open menu.

### Text, analysis and search

- **⌃⌥O (extract text, OCR):** select an area; the *text visible in it* is read and copied as text, not as a
  picture, for example from a video, a scanned document or an error dialog. A small window shows the progress and
  the result. It starts at once, without the screenshot delay; nothing is saved. Paste with ⌘V.
- **⌃⌥I:** capture as usual and see description, facts, links and text.
- **⌃⌥V:** the same for an image you copied elsewhere.
- **⌃⌥F:** search the history, for example `invoice yesterday`. All words must match; similar words are found in
  titles and keywords.

### Advanced analysis

*Settings → Analysis* switches each feature. Results appear in the analysis window (⌃⌥I, ⌃⌥V, menu *Analyze Image
File…*) and in the image history, where *Feature* filters by faces, sensitive data, locations, landmarks, logos or
objects. Green *Observed* is measured in the picture, purple *From metadata* comes from the file, orange *AI
assumption* is unverified. Frames on the preview show positions (green objects, red sensitive areas).

Landmarks, logos, places, context and the two-language description need macOS 27 with Apple Intelligence. Nobody is
identified. *Possible location* is off at first; it never looks anything up online.

**Labels and hardware:** photograph or capture a type label in any orientation and use ⌃⌥I or *Analyze Image
File…*. MacSnip lists codes and the inventory; blue *Decoded from code* is more reliable than recognized text.
Compare important serial numbers with the device. *Export Inventory…* (analysis window, or history for all filtered
images) writes CSV or JSON and asks whether identifiers are masked.

**Anonymize:** *Save Anonymized Copy…* covers found faces, sensitive text, device identifiers and codes in black and offers to save or copy the
result. Detection misses things: check the picture before sharing it. The original is not changed.

### Saving

Enable *Save to File* and pick a folder (default `~/Pictures/MacSnip`); OneDrive and iCloud Drive work like any
folder. Every saved image gets its own `<name>.metadaten.json`. Filename placeholders:
`{date} {time} {millis} {seq} {mode} {display} {width} {height}`.

### Image history

*Settings → History*: turn on *Keep a local image history* and optionally *Also record images copied to the
clipboard*; set number, size (never above 5 % of the disk) and age. If macOS asks about pasting, allow MacSnip under
*Privacy & Security → Paste from Other Apps*.

### Sharing

A click on the share button sends the image only. Its menu offers *with description*, *with recognized text*,
*embedded metadata* and a *ZIP package*, or copies the text. The preview can also be dragged into another app.
Whether the receiving app shows text or keeps metadata depends on that app.

## Deutsch

### Erste Schritte

MacSnip starten; in der Menüleiste erscheint die Schere. Bildschirmaufnahme erlauben und App neu starten.

### Tastenkürzel

| Kürzel | Funktion |
| --- | --- |
| ⌃⌥W | Bereich erfassen (oder der Standardmodus aus *Einstellungen → Aufnahme*) |
| ⌃⌥E | Fenster erfassen |
| ⌃⌥R | Bildschirm unter dem Mauszeiger erfassen |
| ⌃⌥A | Alle Bildschirme erfassen |
| ⌃⌥T | Zeitversetzte Aufnahme: eingestellte Verzögerung, sonst 5 Sekunden |
| ⌃⌥D | Letzte Aufnahme wiederholen |
| ⌃⌥H | Bildarchiv öffnen |
| ⌃⌥F | Intelligente Bildsuche |
| ⌃⌥O | Text aus dem Bildschirm extrahieren |
| ⌃⌥I | Aufnehmen und mit KI analysieren |
| ⌃⌥V | Bild aus der Zwischenablage analysieren |

Unter *Einstellungen → Kurzbefehle* lässt sich jedes ändern, abschalten oder zurücksetzen. Ein Aufnahme-Kürzel
während einer Aufnahme bricht sie ab. VoiceOver nutzt ⌃⌥ als Steuertasten: dann andere Kombinationen wählen. Bei
PC-Tastaturen prüfen, ob ⌥ und ⌘ vertauscht sind (*Systemeinstellungen → Tastatur → Tastaturkurzbefehle →
Sondertasten*).

### Aufnehmen

⌃⌥W drücken, Rechteck aufziehen, loslassen, mit ⌘V einfügen. **Esc** bricht die Auswahl ab. Für ein Fenster ⌃⌥E
drücken und das hervorgehobene Fenster anklicken.

### Zeitversetzt (Menüs und Tooltips)

⌃⌥T drücken (oder *Aufnahmeverzögerung* einstellen und ⌃⌥W), Bereich wählen, dann das Menü öffnen. Ein leuchtender
Rahmen markiert den Bereich; aufgenommen wird nach Ablauf. Das Countdown-Fenster erscheint möglichst außerhalb,
lässt sich verschieben und merkt sich die Position. *Sofort aufnehmen* nimmt direkt auf, *Aufnahme abbrechen* bricht
ab; ein Klick auf das Fenster schließt ein geöffnetes Menü.

### Text, Analyse und Suche

- **⌃⌥O (Text extrahieren, Texterkennung):** Bereich wählen; der *darin sichtbare Text* wird gelesen und als
  Text kopiert, nicht als Bild, etwa aus einem Video, einem Scan oder einer Fehlermeldung. Ein kleines Fenster zeigt
  Fortschritt und Ergebnis. Es startet sofort, ohne Aufnahmeverzögerung; gespeichert wird nichts. Mit ⌘V einfügen.
- **⌃⌥I:** wie gewohnt aufnehmen und Beschreibung, Fakten, Links und Text ansehen.
- **⌃⌥V:** dasselbe für ein anderswo kopiertes Bild.
- **⌃⌥F:** den Verlauf durchsuchen, zum Beispiel `Rechnung gestern`. Alle Wörter müssen passen; ähnliche Wörter
  werden in Titeln und Schlagwörtern gefunden.

### Erweiterte Analyse

Unter *Einstellungen → Analyse* lässt sich jede Funktion schalten. Ergebnisse erscheinen im Analysefenster (⌃⌥I,
⌃⌥V, Menü *Bilddatei analysieren…*) und im Bildarchiv, wo *Merkmal* nach Gesichtern, sensiblen Daten, Orten,
Wahrzeichen, Logos oder Objekten filtert. Grün *Beobachtet* ist im Bild gemessen, violett *Aus Metadaten* stammt aus
der Datei, orange *KI-Vermutung* ist ungeprüft. Rahmen in der Vorschau zeigen Positionen (grün Objekte, rot sensible
Bereiche).

Wahrzeichen, Logos, Orte, Zusammenhang und die zweisprachige Beschreibung benötigen macOS 27 mit Apple Intelligence.
Personen werden nicht identifiziert. *Möglicher Ort* ist anfangs aus und fragt nie online nach.

**Etiketten und Hardware:** ein Typenschild in beliebiger Ausrichtung aufnehmen und ⌃⌥I oder *Bilddatei
analysieren…* verwenden. MacSnip listet Codes und Inventar; blau *Aus Code gelesen* ist verlässlicher als erkannter
Text. Wichtige Seriennummern mit dem Gerät vergleichen. *Inventar exportieren…* (Analysefenster oder Bildarchiv für
alle gefilterten Bilder) schreibt CSV oder JSON und fragt, ob Kennungen maskiert werden.

**Anonymisieren:** *Anonymisierte Kopie speichern…* deckt gefundene Gesichter, sensible Texte, Gerätekennungen und
Codes schwarz ab und
bietet Sichern oder Kopieren an. Die Erkennung übersieht Dinge: Bild vor der Weitergabe prüfen. Das Original bleibt
unverändert.

### Speichern

*Als Datei speichern* aktivieren und Ordner wählen (Standard `~/Pictures/MacSnip`). Jedes gespeicherte Bild erhält
eine eigene `<Name>.metadaten.json`.

### Bildverlauf

*Einstellungen → Verlauf*: *Lokalen Bildverlauf führen* einschalten, optional *Auch Bilder aus der Zwischenablage
aufnehmen*; Anzahl, Größe (nie mehr als 5 % der Festplatte) und Dauer festlegen. Fragt macOS wegen des Einsetzens
nach, MacSnip unter *Datenschutz & Sicherheit → Aus anderen Apps einsetzen* erlauben.

### Teilen

Ein Klick auf das Teilen-Symbol sendet nur das Bild. Das Menü bietet *mit Beschreibung*, *mit erkanntem Text*,
*eingebettete Metadaten* und ein *ZIP-Paket* oder kopiert den Text. Die Vorschau lässt sich auch in ein anderes
Programm ziehen. Ob das Ziel Text anzeigt oder Metadaten behält, hängt von ihm ab.
