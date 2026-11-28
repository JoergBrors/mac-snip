# ADR 0003: Global shortcuts with Carbon

Status: accepted (2026-11-28); the set of shortcuts is defined by [ADR 0015](0015-global-shortcuts-per-action.md)

## Context

System-wide shortcuts are required without observing other keyboard input.

## Decision

`RegisterEventHotKey`, configurable, key names following the current keyboard layout. The region shortcut defaults
to **⌃⌥W**.

## History of the default

⌥Q, then ⌥W, then ⌃⌥W, all on the same day. Option-only combinations take away characters (⌥W types ∑ on a German
layout); ⌘W would break closing windows. Settings schema 2 and 3 replace only a stored former default.

## Alternatives

Global `NSEvent` monitors or event taps (need extra privacy permissions and see all keys); third-party libraries.

## Consequences

No Accessibility or Input Monitoring permission is requested by this design. A registered combination is taken from
other apps while MacSnip runs. Conflicts with the system are reported; those with other apps cannot all be detected.
