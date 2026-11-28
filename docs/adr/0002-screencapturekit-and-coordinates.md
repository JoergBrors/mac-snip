# ADR 0002: ScreenCaptureKit and a single coordinate convention

Status: accepted (2026-11-28)

## Context

Displays may differ in scale factor and have negative origins. AppKit and Quartz use opposite y axes.

## Decision

Capture with `SCScreenshotManager`. Internally use Quartz global points; convert once at the UI boundary.
Plan each display segment in a pure `CompositionPlanner`, capture at native resolution, and compose with the
highest involved scale factor. Exclude MacSnip's windows through the content filter.

## Alternatives

`CGWindowListCreateImage` (obsoleted by Apple); capturing at the lowest scale (loses detail).

## Consequences

Geometry is unit testable. Lower-density segments are upscaled, uncovered gaps are transparent, composed images
are 8 bits per channel. MacSnip cannot capture its own windows.
