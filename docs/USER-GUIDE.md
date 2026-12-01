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
| ⌃⌥K | Open the camera; take a picture |
| ⌃⌥J | Open the scanner; scan |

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
- **Translate:** in the result window, choose a language and click *Translate*. Apple Intelligence translates on the
  Mac (macOS 26 or later); *Copy Translation* puts the result on the clipboard. Translations can contain errors.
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

### Camera and iPhone

⌃⌥K (menu *Camera…*) opens the camera window; macOS asks for camera access the first time.

- **iPhone as camera:** same Apple Account on both devices with two-factor authentication, Wi-Fi and Bluetooth on,
  *Continuity Camera* enabled on the iPhone (iOS 16 or newer); keep it nearby, locked and still, or connect it by
  cable. It then appears in the camera list together with built-in and USB cameras.
- **Take a picture:** button, space bar or ⌃⌥K again. With a delay, a second press cancels. If still capture is not
  possible, a video frame is used.
- **Import from iPhone/iPad…:** choose *Take Photo* or *Scan Documents*; macOS runs the capture on the device.
- **Live text and codes** shows what is currently readable; nothing is saved.
- **Batch mode:** no preview and no clipboard; click a thumbnail to analyze it, *Export* writes the inventory of all
  pictures. Removing a thumbnail only removes it from the batch, not saved files or history entries. When many
  pictures arrive at once, some are stored without analysis; analyze them again in the history.
- Closing the window switches the camera off.

#### Wireless setup and troubleshooting

No cable is needed. Requirements ([Apple](https://support.apple.com/en-us/102546)): iPhone XR or newer with iOS 16 or
newer; the same Apple Account with two-factor authentication; Wi-Fi and Bluetooth on both; *Settings → General →
AirPlay & Continuity → Continuity Camera* on; the iPhone shares no cellular connection and the Mac no internet
connection; the Mac is not using AirPlay or Sidecar. Place the iPhone nearby, locked, stable, rear camera towards you,
preferably in landscape.

If it does not appear: first look in QuickTime Player (*New Movie Recording*, menu next to the record button). Missing
there too means the cause is outside MacSnip. Check the requirements, install updates, unlock and lock the iPhone once
after a restart, connect it by cable and trust the Mac, restart iPhone or Mac. After *Disconnect* on the iPhone or
leaving Bluetooth range, connect it by cable once to add it back.

While MacSnip is open it shows when the camera sends no picture (call, unlocked or paused iPhone) and reconnects. If
the iPhone disappears, another camera is used and named; the iPhone is used again when it returns.

#### Status, notifications and diagnostics

The menu shows whether an iPhone camera is listed; its submenu lists the cameras and refreshes the list. *Settings →
Camera* shows permission status and troubleshooting hints and offers the preferred camera, automatic reconnection,
the menu indicator, notifications (off by default) and diagnostics. *Refresh camera list* reads macOS's list again;
it cannot make macOS search. MacSnip cannot tell why a camera is missing, whether the iPhone is locked or how it is
connected. After three unsuccessful automatic reconnections use *Try Again*.

### Scanning

⌃⌥J (menu *Scanner…*) searches for scanners. Choose device, source, color mode, resolution and paper size (only what
the device reports), then *Preview* or *Scan*; *Cancel* stops. Each scan adds pages; *Save searchable PDF…* writes
all of them. Click a page to analyze it. Closing the window discards unsaved pages (the history keeps them if enabled).

- **Local network:** allow MacSnip under *System Settings → Privacy & Security → Local Network* and search again.
- **Not listed:** scanners macOS does not support may work with SANE: `brew install sane-backends`.
- **Manual SANE device:** if SANE does not find a network scanner, enter the backend and its configuration line, as in
  `man sane-<backend>`. Example for one Samsung model: backend `xerox_mfp`, line `tcp <name or address> 9400`.
- *Automatic* paper size uses the whole glass, and for the feeder the length of A4 (US, Canada, Mexico: Letter).
- *Crop and straighten* works only when the sheet stands out from the background.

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
| ⌃⌥K | Kamera öffnen; Bild aufnehmen |
| ⌃⌥J | Scanner öffnen; scannen |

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

### Kamera und iPhone

⌃⌥K (Menü *Kamera…*) öffnet das Kamerafenster; beim ersten Mal fragt macOS nach dem Kamerazugriff.

- **iPhone als Kamera:** gleicher Apple Account mit Zwei-Faktor-Authentifizierung auf beiden Geräten, WLAN und
  Bluetooth an, *Integrationskamera* auf dem iPhone aktiviert (iOS 16 oder neuer); in der Nähe, gesperrt und ruhig
  halten oder per Kabel verbinden. Es erscheint dann neben eingebauten und USB-Kameras in der Liste.
- **Aufnehmen:** Knopf, Leertaste oder erneut ⌃⌥K. Bei Verzögerung bricht ein zweiter Druck ab. Ist keine
  Fotoaufnahme möglich, wird ein Videobild verwendet.
- **Von iPhone/iPad importieren…:** *Foto aufnehmen* oder *Dokumente scannen* wählen; macOS führt die Aufnahme auf
  dem Gerät aus.
- **Live Text und Codes** zeigt das gerade Lesbare; nichts wird gespeichert.
- **Serienmodus:** keine Vorschau, keine Zwischenablage; ein Klick auf ein Vorschaubild analysiert es, *Exportieren*
  schreibt das Inventar aller Bilder. Entfernen löscht nur aus der Serie, nicht gespeicherte Dateien oder Einträge im
  Bildarchiv. Kommen viele Bilder auf einmal, werden einige ohne Analyse gespeichert; im Bildarchiv erneut
  analysieren.
- Mit dem Schließen des Fensters wird die Kamera ausgeschaltet.

#### Drahtlos einrichten und Fehler beheben

Ein Kabel ist nicht nötig. Voraussetzungen ([Apple](https://support.apple.com/de-de/102546)): iPhone XR oder neuer mit
iOS 16 oder neuer; gleicher Apple Account mit Zwei-Faktor-Authentifizierung; WLAN und Bluetooth auf beiden Geräten;
*Einstellungen → Allgemein → AirPlay & Integration → Integrationskamera* an; das iPhone teilt keine
Mobilfunkverbindung und der Mac keine Internetverbindung; der Mac nutzt weder AirPlay noch Sidecar. Das iPhone in der
Nähe, gesperrt, stabil, mit der Rückkamera zu dir aufstellen, am besten im Querformat.

Erscheint es nicht: zuerst im QuickTime Player nachsehen (*Neue Videoaufnahme*, Menü neben dem Aufnahmeknopf). Fehlt
es auch dort, liegt die Ursache außerhalb von MacSnip. Voraussetzungen prüfen, Updates installieren, nach einem
Neustart das iPhone einmal entsperren und wieder sperren, per Kabel verbinden und dem Mac vertrauen, iPhone oder Mac
neu starten. Nach *Trennen* auf dem iPhone oder außerhalb der Bluetooth-Reichweite einmal per Kabel verbinden.

MacSnip zeigt bei geöffnetem Fenster an, wenn die Kamera kein Bild liefert (Anruf, entsperrtes oder pausiertes
iPhone), und verbindet neu. Verschwindet das iPhone, wird eine andere Kamera verwendet und genannt; kehrt es zurück,
wird es wieder genutzt.

#### Status, Mitteilungen und Diagnose

Das Menü zeigt, ob eine iPhone-Kamera gemeldet wird; das Untermenü listet die Kameras und aktualisiert die Liste.
*Einstellungen → Kamera* zeigt Berechtigung und Hinweise zur Fehlersuche und bietet bevorzugte Kamera, automatisches
Neuverbinden, Menüanzeige, Mitteilungen (anfangs aus) und Diagnose. *Kameraliste aktualisieren* liest die Liste von
macOS neu ein; eine Suche kann es nicht auslösen. MacSnip kann nicht erkennen, warum eine Kamera fehlt, ob das
iPhone gesperrt ist oder wie es verbunden ist. Nach drei erfolglosen automatischen Versuchen *Erneut versuchen*
wählen.

### Scannen

⌃⌥J (Menü *Scanner…*) sucht Scanner. Gerät, Quelle, Farbmodus, Auflösung und Papierformat wählen (nur was das Gerät
meldet), dann *Vorschau* oder *Scannen*; *Abbrechen* stoppt. Jeder Scan fügt Seiten hinzu; *Durchsuchbares PDF
speichern…* schreibt alle. Ein Klick auf eine Seite analysiert sie. Beim Schließen werden ungespeicherte Seiten
verworfen (das Bildarchiv behält sie, wenn aktiviert).

- **Lokales Netzwerk:** MacSnip unter *Systemeinstellungen → Datenschutz & Sicherheit → Lokales Netzwerk* erlauben
  und erneut suchen.
- **Nicht gelistet:** Von macOS nicht unterstützte Scanner funktionieren eventuell mit SANE:
  `brew install sane-backends`.
- **Manuelles SANE-Gerät:** Findet SANE einen Netzwerkscanner nicht, Backend und Konfigurationszeile laut
  `man sane-<backend>` eintragen. Beispiel für ein Samsung-Modell: Backend `xerox_mfp`, Zeile
  `tcp <Name oder Adresse> 9400`.
- Das Papierformat *Automatisch* nutzt das ganze Glas und beim Einzug die Länge von A4 (USA, Kanada, Mexiko:
  Letter).
- *Zuschneiden und begradigen* wirkt nur, wenn sich das Blatt vom Hintergrund abhebt.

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
