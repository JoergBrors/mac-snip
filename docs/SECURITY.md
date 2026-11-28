# Security and privacy

- No network code, telemetry, analytics or third-party dependencies.
- Screen content is read only during a capture started by the user.
- The global shortcut uses Carbon `RegisterEventHotKey`: only the registered combination is delivered.
  The recorder sees keys only while focused in MacSnip's settings window.
- Logging (OSLog) accepts static messages and error codes only.
- Settings: UserDefaults. History (off by default): metadata and file paths in
  `~/Library/Application Support/MacSnip/history.json`.
- "Open" in the preview of a clipboard-only capture writes a PNG into the temporary directory so that another
  app can open it. MacSnip does not delete that file itself.
- Files are written without overwriting existing ones. Filename templates are sanitized against path traversal.
- Not sandboxed. Release builds enable the Hardened Runtime without additional entitlements.
- Clipboard content is readable by other apps and may be synced by Universal Clipboard.
- Signing credentials come only from the environment, Keychain or GitHub Secrets.
