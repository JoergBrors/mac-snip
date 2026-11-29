# Security and privacy

- No network code, telemetry, analytics or third-party dependencies.
- Screen content is read only during a capture started by the user.
- The global shortcuts use Carbon `RegisterEventHotKey`: only the registered combinations are delivered.
  The recorder sees keys only while focused in MacSnip's settings window.
- Logging (OSLog) accepts static messages and error codes only.
- Settings: UserDefaults. Image history (off by default): compressed images, recognized text and descriptions in
  `~/Library/Application Support/MacSnip/Library`, not encrypted beyond FileVault, excluded from backups.
- Clipboard recording (separate switch) captures images from any app; items marked concealed or transient are
  skipped, other confidential images are not recognised as such.
- On-request actions (text extraction, capture and analyze, clipboard analysis) run even when automatic
  description is off. Clipboard analysis reads the pasteboard only then and never concealed items. Extracted text
  goes to the clipboard.
- Search uses on-device word embeddings; queries are not stored.
- Releases: signing credentials exist only in the approval-protected environment `release-signing`; a version tag
  publishes and pushes the cask to the Homebrew tap ([release architecture](RELEASE-ARCHITECTURE.md)).
- Device identifiers (serial numbers, MAC, IMEI) and code contents, including Wi-Fi codes with passwords, are
  stored unmasked in the history and metadata files while those features are on. Export masks them unless chosen
  otherwise; shared packages omit them; CSV cells are protected against formula injection. Codes are never opened.
- Advanced analysis stores only masked excerpts of sensitive findings, but the recognized text next to them is
  complete. With the metadata inspector on, history and metadata files keep file metadata including GPS.
- No person is identified; face detection stores positions only. Locations are never looked up online.
- Anonymization is best effort: it covers what was found with opaque black in a copy. It is not a guarantee.
- Shared packages and text omit location hints and file metadata, but may contain recognized text where chosen, and
  context descriptions that mention places.
- Analysis uses Vision and the on-device system language model only; nothing is sent anywhere. Model output is
  only displayed, never executed.
- The `.metadaten.json` file next to each saved image contains recognized text, also in synced folders. Turn off *Describe image
  contents* to write technical data only.
- Sharing sends the image only unless another option is chosen. Embedded metadata never contains the recognized
  text; the ZIP package and *with recognized text* do.
- Opening, dragging or sharing an unsaved image writes a temporary PNG, removed at the next start of MacSnip.
- Files are written without overwriting existing ones. Filename templates are sanitized against path traversal.
- Not sandboxed. Release builds enable the Hardened Runtime with one entitlement, `com.apple.security.device.camera`.

## Scanners

- Network use only for scanners, when the scanner window is opened or a scan is started: ImageCaptureCore or an
  installed SANE program contacts devices on the local network. Scans may travel unencrypted, depending on device and
  protocol.
- SANE runs as the current user with arguments passed as an array (no shell), a minimal environment and time limits.
  MacSnip runs `scanimage` only from the usual Homebrew and MacPorts folders; whoever can write there can replace it.
- A manual entry is limited to a plain backend name and one line, stored in settings and MacSnip's own folder.
- Temporary scan files are private and deleted after loading; a crash can leave them in the temporary folder.
- Recognized text is not logged. Saved PDFs contain the recognized text.

## Camera

- Activated only by opening the camera window; released when it closes. No audio, no video recording.
- While the menu indicator or camera notifications are enabled, MacSnip reads the list of cameras; this activates
  none. Notifications contain the device name, which can include a person's name, and may appear on the lock screen
  according to your macOS settings. Diagnostics stay on screen; nothing is logged or sent.
- Live reading keeps recognized text in memory only and logs nothing of it.
- Pictures are processed on the device and follow your clipboard, file and history settings. Saved files are
  re-encoded and carry no camera EXIF or location data; metadata read from the original may appear in the analysis,
  the history and `.metadaten.json`.
- Anonymization is optional and manual: pictures are stored as taken.
- Continuity Camera is an Apple connection between your own devices; MacSnip itself opens no network connection.
- Clipboard content is readable by other apps and may be synced by Universal Clipboard.
- Signing credentials come only from the environment, Keychain or GitHub Secrets.
