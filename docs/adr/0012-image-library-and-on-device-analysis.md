# ADR 0012: Opt-in image library with on-device analysis

Status: accepted (2026-11-28), extended by [ADR 0016](0016-on-demand-actions-and-smart-search.md) and [ADR 0017](0017-advanced-on-device-analysis.md); replaces the history part of [ADR 0005](0005-settings-storage-history.md)

## Context

Users want a temporary history that also covers images copied to the clipboard, described and structured, with a
browser, bounded disk use and a metadata file next to saved screenshots.

## Decision

- **Opt-in.** The library is off by default; clipboard recording has its own switch. Nothing is retained silently.
- **Storage** in `~/Library/Application Support/MacSnip/Library` (mode 0700, excluded from backups): HEIC (JPEG as
  fallback), at most 5120 px per edge, JPEG thumbnails, one JSON index, identical images stored once.
- **Limits:** count, size and age; the size is capped at 5 % of the disk's total capacity. Oldest entries go first.
  Index size is not counted. If the disk size cannot be read, nothing is deleted or added.
- **Analysis on the device only:** Vision (text, labels, barcodes) and `NSDataDetector`; descriptions with the
  system language model on macOS 26+, with image input on macOS 27+ where supported. Private Cloud Compute is not
  used. Without a model the extracted data is used.
- **One metadata file per saved image,** `<image file>.metadaten.json`, written immediately and updated after
  the analysis. A foreign or unreadable file of that name is kept as `<image file>.alt-<time>.json`.
- **Image description:** a model with image input is asked to describe the picture itself
  (`visualDescription`), not only its text.
- **Clipboard:** the change counter is polled once a second while enabled (macOS has no notification). Concealed,
  transient and auto-generated items, rich text copies and MacSnip's own writes are skipped.

- **Sharing:** image only by default. Optional: description or recognized text as an additional share item, title,
  description and keywords embedded as IPTC/XMP in a temporary PNG, or a ZIP with image, text and JSON. Many
  messaging services strip embedded metadata or ignore the text item; the ZIP survives transfer unchanged.

## Alternatives

SQLite or Core Data (not needed for a few thousand entries); keeping PNGs (several times larger); cloud analysis
(excluded by the privacy rules).

## Consequences

The library can contain confidential material, unencrypted beyond FileVault. The `.metadaten.json` files carry recognized
text into synced folders. Model output may be wrong. macOS may ask before MacSnip reads the clipboard. The former
metadata-only history file `history.json` is no longer read.
