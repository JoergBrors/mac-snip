# ADR 0023: On-device translation of extracted text

Status: accepted (2026-12-01); extends [ADR 0016](0016-on-demand-actions-and-smart-search.md)

## Context

Users want to translate the text they extract from the screen, using AI.

## Decision

- The result window of *Extract text* offers a target language and *Translate*. Nothing is translated automatically.
- Translation uses Apple's on-device system language model (macOS 26+, Apple Intelligence). No cloud service.
- The recognized text stays on the clipboard; the translation is copied only with *Copy translation*.
- Text and translation are not saved, recorded or logged. Only the chosen language is stored in the settings.
- Long text is translated in parts split at line ends. If one part fails, no partial result is shown.
- Screen text is passed as data, not as instructions, and the output is only displayed or copied. The model's
  guardrails for content transformation are used, since the text is the user's own content.

## Alternatives

Apple's Translation framework: dedicated translation models, but its sessions are bound to SwiftUI before macOS 26
and languages may need a download. An online AI service: excluded by the local-processing rule.

## Consequences

Without Apple Intelligence the window explains why translation is missing. Quality depends on the model; the result is
marked as possibly wrong.
