# Security and privacy

- No network code, telemetry, analytics or third-party dependencies.
- Screen content is read only during a capture started by the user.
- The global shortcut uses Carbon `RegisterEventHotKey`: only the registered combination is delivered.
  The recorder sees keys only while focused in MacSnip's settings window.
- Logging (OSLog) accepts static messages and error codes only.
- Settings: UserDefaults. Image history (off by default): compressed images, recognized text and descriptions in
  `~/Library/Application Support/MacSnip/Library`, not encrypted beyond FileVault, excluded from backups.
- Clipboard recording (separate switch) captures images from any app; items marked concealed or transient are
  skipped, other confidential images are not recognised as such.
- Analysis uses Vision and the on-device system language model only; nothing is sent anywhere. Model output is
  only displayed, never executed.
- The `.metadaten.json` file next to each saved image contains recognized text, also in synced folders. Turn off *Describe image
  contents* to write technical data only.
- Sharing sends the image only unless another option is chosen. Embedded metadata never contains the recognized
  text; the ZIP package and *with recognized text* do.
- Opening, dragging or sharing an unsaved image writes a temporary PNG, removed at the next start of MacSnip.
- Files are written without overwriting existing ones. Filename templates are sanitized against path traversal.
- Not sandboxed. Release builds enable the Hardened Runtime without additional entitlements.
- Clipboard content is readable by other apps and may be synced by Universal Clipboard.
- Signing credentials come only from the environment, Keychain or GitHub Secrets.
