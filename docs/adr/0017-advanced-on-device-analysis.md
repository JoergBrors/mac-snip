# ADR 0017: Advanced on-device image analysis with provenance

Status: accepted (2026-11-29); extends [ADR 0012](0012-image-library-and-on-device-analysis.md) and
[ADR 0016](0016-on-demand-actions-and-smart-search.md); extended by
[ADR 0018](0018-orientation-codes-and-hardware-inventory.md) (metadata schema 3, provenance *barcode*)

## Context

Requested: landmarks, locations, logos, objects with positions, scenes, context, file metadata, confidence,
privacy detection with anonymization and German and English descriptions, all locally, with macOS 14 support.

Apple's SDK (27.2) offers no recognizer for landmarks, logos or license plates and no general object detector with
names. `VNDetectFaceLandmarks` concerns facial features, not monuments. Bundling a third-party Core ML model would
break the no-dependency rule and add size and licensing questions.

## Decision

| Feature | Method | Provenance | macOS |
| --- | --- | --- | --- |
| Scene | Vision classification | observed, Vision confidence | 14 |
| Objects | saliency regions classified by Vision; animal, human and face rectangles | observed, Vision confidence | 14 |
| Faces, sensitive text, plates | Vision rectangles and text; patterns with IBAN and Luhn checksums | observed, "possible" | 14 |
| File metadata | ImageIO (EXIF, GPS, TIFF, IPTC, XMP) | metadata | 14 |
| Location hints | GPS; addresses in the text; model | metadata, observed, assumption | 14 (model: 27) |
| Landmarks, logos, context, second language | system language model with image input | assumption | 27 |

- Every result carries its **provenance**. No confidence number is made up: numbers exist only where Vision
  reports one; model results have none.
- The model is told not to identify people or infer personal traits and to leave fields empty when unsure. Only
  requested fields are kept.
- Each feature can be switched off; disabled features are neither run nor stored. Location and the second language
  are off by default.
- No reverse geocoding or maps: both would use the network.
- Results are an optional `advanced` object in the analysis; `metadaten.json` uses schema version 2. Version 1 files
  and history entries remain readable.
- **Privacy:** only masked excerpts are stored for findings. Anonymization covers areas with opaque black in a copy;
  it asks first, states that detection is incomplete, never changes the original and writes no metadata file.
- Sharing never includes location hints or original file metadata; model guesses in shared text are labelled.

## Alternatives

Core ML models for detection, landmarks or logos (dependency, size, licenses); cloud vision services (excluded);
blurring instead of covering (can be reversible).

## Consequences

Landmark and logo results depend entirely on a general model and can be wrong or missing; their accuracy has not
been measured. Object names come from a classifier over salient regions and are English. License plate patterns
cover German formats. Analyses take longer. The history and metadata files still contain the full recognized text,
including sensitive text, and file metadata including GPS when those features are on.
