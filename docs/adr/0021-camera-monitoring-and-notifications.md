# ADR 0021: Camera monitoring and notifications

Status: accepted (2026-11-29); extends [ADR 0019](0019-camera-and-continuity-camera.md), changes timings of
[ADR 0020](0020-wireless-camera-resilience.md)

## Context

Users want to see whether the iPhone is available, be told about changes and get help when it is missing, without
cameras being switched on and without claims macOS cannot support.

## Decision

- **Events:** discovery key-value observation, `wasConnected`/`wasDisconnected`, session `wasInterrupted`,
  `interruptionEnded`, `runtimeError` and observation of the running device's `isSuspended`.
- **Monitor:** `CameraMonitor` only lists devices; it never creates an input or starts a session. It runs while the
  menu indicator (default on) or notifications (default off) need it. Changes are reported after 3 s of stability.
- **Polling:** only while the camera window is open, every 2 s, reading the age of the last frame, because no event
  reports a silent stream. Interrupted after 2 misses; at most 3 automatic restarts per interruption (every 4 further
  misses), then MacSnip waits for an event or the user. Automatic reconnection and return can be switched off.
- **Notifications:** `UserNotifications`, permission requested when switched on. Connections (iPhone and iPad only by
  default) and interruptions, not while the camera window is the key window.
- **Preferred camera:** identifier and name are stored; *Automatic* prefers the iPhone.
- **Honesty:** guidance lists possibilities and says macOS gives no reason. Lock state is never stated. The
  diagnostics show public properties; `transportType` is shown as the raw code without interpretation. The device's
  unique identifier is not shown.
- **Rescan:** rebuilds the discovery session. It cannot make macOS search.

## Consequences

MacSnip lists cameras from launch on while the menu indicator is enabled. A restart triggered while an iPhone is
paused has not been observed on real hardware.
