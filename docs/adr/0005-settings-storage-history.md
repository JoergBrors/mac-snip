# ADR 0005: Local storage for settings, files and history

Status: accepted (2026-11-28); history decision superseded by [ADR 0012](0012-image-library-and-on-device-analysis.md)

## Decision

Settings are one versioned JSON value in UserDefaults, decoded tolerantly with migrations. The output folder is a
bookmark. Files are written without overwriting. ~~History is opt-in, metadata only, in a JSON file.~~ (now the image library of ADR 0012) Clipboard and
file output are independent. No image data is stored in UserDefaults.

## Alternatives

One UserDefaults key per setting (harder to migrate); SQLite (unnecessary).

## Consequences

New optional properties must be listed in `SettingsMigrator.optionalKeys`.
