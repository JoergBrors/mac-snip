# ADR 0003: Global shortcut with Carbon, default Option+W

Status: accepted (2026-11-28); default changed from Option+Q to Option+W the same day

## Context

A system-wide shortcut is required without observing other keyboard input.

## Decision

`RegisterEventHotKey`. Default ⌥W (key code 13), configurable. Key names follow the current keyboard layout.
Settings schema 2 migrates a stored former default (⌥Q) and keeps other custom shortcuts.

## Alternatives

Global `NSEvent` monitors or event taps (need extra privacy permissions and see all keys); third-party libraries.

## Consequences

No Accessibility or Input Monitoring permission is requested by this design. The combination is taken from other
apps while MacSnip runs (⌥W no longer types its layout character). Conflicts are reported.
