# ADR 0004: Capture after the countdown, with a visible frame

Status: accepted (2026-11-28)

## Context

Users want to open menus and tooltips after choosing the area, and need to see which area will be captured.

## Decision

Pipeline: select, store coordinates, close overlay, restore focus, count down, capture live pixels, export.
Optionally the countdown precedes selection. A cancellable task with `ContinuousClock` deadlines; one operation
at a time, enforced with a state machine. During the countdown a glowing, click-through frame marks the area; it
is removed before capture and belongs to MacSnip, so the content filter excludes it.

The countdown window offers *Capture Now* (ends the countdown, not the capture) and *Cancel*. It is placed outside
the capture area where possible, can be dragged, and remembers the position.

## Alternatives

Capturing first and delaying the save (defeats the purpose); keeping the dimming overlay (blocks interaction).

## Consequences

No frame with "delay before selection". The frame does not follow a moved window. A display configuration change
aborts the capture. Clicking the countdown window can close an open menu.
