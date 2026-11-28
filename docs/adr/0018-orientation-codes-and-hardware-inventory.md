# ADR 0018: Orientation, codes and hardware inventory

Status: accepted (2026-11-29); extends [ADR 0017](0017-advanced-on-device-analysis.md)

## Context

Product and type labels are often photographed sideways. Users want codes decoded and manufacturer, model, part and
serial numbers, product numbers, MAC addresses and specifications extracted, searchable and exportable, without
cloud services, and identifiers protected.

## Decision

- **Orientation:** text is recognized at all four quarter turns on a downscaled copy; lines running left to right
  are scored by confidence and length. Another turn must beat the original by 25 %. Analysis (and *Extract text*)
  reads the upright copy; all positions are mapped back to the original, which is never changed. EXIF orientation is
  already applied when files are loaded.
- **Codes:** Vision's barcode detection (all orientations). CoreImage is used to generate test codes only. GTIN check
  digits are verified; GS1 identifiers 01, 10, 21 and 240 are read.
- **Inventory:** pattern extraction from text lines and code contents (labelled values in German and English, MAC and
  IMEI formats with checksum, units, a fixed list of manufacturer names). No online lookup.
- **Provenance:** `observed` (text), new `barcode` (decoded), `metadata`, `assumption` (product recognition by the
  system model, macOS 27). The same value from text and code is kept twice, so agreement is visible. The model is
  told never to supply model, part or serial numbers.
- **Privacy:** serial numbers, MAC addresses, IMEIs and every code other than a plain product number are sensitive
  findings; anonymization searches the picture as is and upright. Export asks whether identifiers are masked
  (default button) or included. Shared packages omit identifiers and non-product codes.
- **Export:** JSON, or CSV with one value per row, RFC 4180 quoting, UTF-8 with byte order mark, and an apostrophe
  before cells a spreadsheet would treat as formulas.
- **Compatibility:** additions are optional; metadata schema 3. Settings schema 4 switches the new features on for a
  stored selection.

## Alternatives

Core ML label or object models (dependencies); EXIF orientation only (does not help screenshots or photos without
it); online product databases (excluded).

## Consequences

Extraction is only as good as text recognition: similar characters (0/O, 1/I) can be confused, and a decoded code is
more reliable than read text. Unlabelled serial or part numbers are not recognized; the manufacturer list is
incomplete; only text in the dominant orientation is read. Orientation detection adds about 0.2 s on the development
Mac. Verified with synthetic labels only, not with photographs. The history keeps identifiers unmasked.
