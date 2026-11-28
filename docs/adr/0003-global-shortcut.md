# ADR 0003: Global shortcut with Carbon, default Control+Option+W

Status: accepted (2026-11-28); amended the same day

## Amendment: default Control+Option+W

The default is now ⌃⌥W (previously ⌥Q, then ⌥W). Option-only combinations take away characters (⌥W types ∑ on
a German layout); ⌘W would break closing windows. ⌃⌥W was not among the enabled macOS system hotkeys of the
development Mac and types no character. Limits: shortcuts of other apps cannot be checked completely, and
VoiceOver uses ⌃⌥. Settings schema 3 replaces a stored former default only. The text below describes the
earlier default.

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
