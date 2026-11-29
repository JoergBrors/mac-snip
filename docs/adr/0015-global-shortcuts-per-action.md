# ADR 0015: One global shortcut per function

Status: accepted (2026-11-28); extends and partly replaces [ADR 0003](0003-global-shortcut.md)

## Context

All important functions should be reachable system-wide. The owner proposed ten Control+Option combinations,
subject to a conflict check, and then asked for one for *all screens* as well.

## Decision

| Action | Default |
| --- | --- |
| Capture region (runs the configured default mode) | ⌃⌥W |
| Capture window | ⌃⌥E |
| Capture screen | ⌃⌥R |
| Capture all screens (added after the proposal) | ⌃⌥A |
| Delayed capture (default delay, otherwise 5 s) | ⌃⌥T |
| Repeat last capture | ⌃⌥D |
| Open image history | ⌃⌥H |
| Smart image search | ⌃⌥F |
| Extract text from the screen | ⌃⌥O |
| Capture and analyze | ⌃⌥I |
| Analyze clipboard image | ⌃⌥V |

- All use Carbon `RegisterEventHotKey`; the hot key identifier selects the action. Key repeat is ignored.
- Each can be changed or turned off under *Settings → Shortcuts*. A combination used by another action is refused;
  if the system refuses one, the previous shortcut stays. Failures at start are reported once.
- Settings keep the former `shortcut` property for region capture and store only changed or disabled others, so no
  schema migration is needed. If stored values collide, the first action keeps the combination.
- A capture shortcut pressed during a capture cancels it.

## Conflict check

On 2026-11-28, on the development Mac (macOS 27.2, German layout): none of the eleven was among the 173 enabled system
hotkeys, none types a character with that modifier pair, all registered exclusively, and no window manager or
launcher was installed.

Not covered: shortcuts of other applications and other Macs. **VoiceOver uses ⌃⌥** as its modifier; window managers
such as Rectangle use several of these combinations by default.

## Alternatives

One shortcut and a chooser (slower); ⌃⌥⌘ combinations (safer, awkward).

## Consequences

MacSnip takes eleven combinations while running. Users with conflicts disable or change them.

Update 2026-11-29: a thirteenth action, scanner (⌃⌥J, [ADR 0022](0022-scanner-providers.md)), passed the same check.

Update 2026-11-29: a twelfth action, camera (⌃⌥K, [ADR 0019](0019-camera-and-continuity-camera.md)). On the development Mac
it was not an enabled system shortcut, typed no character and could be registered.
