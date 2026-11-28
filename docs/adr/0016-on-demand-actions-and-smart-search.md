# ADR 0016: On-demand text extraction, analysis and smart search

Status: accepted (2026-11-28); extends [ADR 0012](0012-image-library-and-on-device-analysis.md)

## Context

Users want to read text from the screen, analyze a capture or clipboard image immediately, and find images without
remembering exact wording.

## Decision

- A capture has a **purpose**. *Extract text* recognizes the text and copies it; no image is copied, saved or added to
  the history. Without recognized text the clipboard is unchanged. It starts at once, ignoring the screenshot
  delay, runs text recognition only, and shows a floating panel with the progress and the result without taking the
  focus. The recognition model is warmed up in the background a few seconds after launch, because its first
  preparation by macOS was measured at more than 20 seconds (later runs below one second).
- *Capture and analyze* is a normal capture followed by an analysis window.
- *Analyze clipboard image* reads the pasteboard only on this request; concealed items are never read; nothing is
  added by this action itself.
- Explicitly requested analyses run even when automatic description (*Describe image contents*) is off.
- **Smart search** ranks the history: every query word must match, title and keywords weigh most; words with a
  similar meaning match titles and keywords through Apple's on-device word embeddings; fill words are ignored;
  *today/heute* and *yesterday/gestern* filter by date. Everything stays on the device.

## Alternatives

Asking the language model to rank every item (slow, not reproducible); a vector database (unnecessary for this
size).

## Consequences

Similarity depends on the embeddings macOS provides and only covers single known words. macOS may ask before the
clipboard is read.
