# ADR 0020: Wireless camera resilience

Status: accepted (2026-11-29); extends [ADR 0019](0019-camera-and-continuity-camera.md)

## Context

An iPhone used wirelessly can appear late, pause (call, unlock, pause button), stop sending pictures or disappear.
Public AVFoundation APIs choose the transport; an app neither selects nor needs to know whether it is Wi-Fi or USB.

## Decision

- No own networking and no iOS app; wireless and cable use the same device handling.
- Connections: key-value observation of the discovery session. A start is attempted three times.
- Health: once a second the running camera must be connected, not suspended and have a video frame at most 2 s old.
  After 3 misses the window shows *interrupted* and blocks capture; after 8 more the session is restarted, repeatedly.
- Older frames are never used as a picture, and switching cameras discards the previous frame.
- Loss: switch to another camera and say so. When the preferred camera (the one the user chose, otherwise the iPhone)
  reappears, switch back, but not during a countdown or capture. A countdown on a lost camera is cancelled.
- Polling is used instead of session interruption notifications, because it also covers silent connections.

Update: [ADR 0021](0021-camera-monitoring-and-notifications.md) adds the interruption notifications, changes the
timings (2 s, 2 and 4 misses) and limits automatic restarts to 3.

## Consequences

Timings are estimates and have not been tuned with real wireless interruptions. After some disconnects macOS lists
the iPhone again only after a cable connection (Apple's behaviour).
