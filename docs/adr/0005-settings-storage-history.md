# ADR 0005: Local storage for settings, files and history

Status: accepted (2026-11-28); history decision superseded by [ADR 0012](0012-image-library-and-on-device-analysis.md)

## Decision

Settings are one versioned JSON value in UserDefaults, decoded tolerantly with migrations. The output folder is a
bookmark. Files are written without overwriting. History is opt-in, metadata only, in a JSON file. Clipboard and
file output are independent. No image data is stored in UserDefaults or history.

## Alternatives

One UserDefaults key per setting (harder to migrate); SQLite (unnecessary for at most 500 entries).

## Consequences

New optional properties must be listed in `SettingsMigrator.optionalKeys`.
