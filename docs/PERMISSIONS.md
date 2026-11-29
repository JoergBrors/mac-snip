# Permissions

| Permission | When | Why |
| --- | --- | --- |
| Screen Recording | required | macOS requires it to read screen content (ScreenCaptureKit) |
| Notifications | only if enabled | capture notifications; camera connections and interruptions |
| Paste from other apps (macOS 15.4+) | clipboard recording, or *Analyze clipboard image* (⌃⌥V) | read images other apps copied |
| Camera | only when you open the camera window (⌃⌥K) | pictures and live reading from iPhone, built-in or USB cameras |
| Local Network | scanner window, network scanners | find scanners and receive scans (also for the SANE program MacSnip starts) |
| Login item | only if enabled | launch at login (`SMAppService`) |

No Accessibility, Full Disk Access, microphone or administrator rights.

Camera: the system asks on first use. If denied, enable MacSnip under *System Settings → Privacy & Security → Camera*
and reopen the camera window. The camera is released when the window closes. *Import from iPhone/iPad* is performed
by macOS itself.

Listing cameras (menu indicator, camera settings) needs no permission and switches no camera on.

Grant: *System Settings → Privacy & Security → Screen & System Audio Recording → MacSnip*, then restart MacSnip.
The onboarding window and *Settings → Privacy* show the status and link there. MacSnip distinguishes not
requested, not granted, revoked and granted. Newer macOS versions may ask you to confirm access periodically.

If the permission seems stuck after rebuilding an ad-hoc signed app, remove MacSnip from the list and add it
again, or run `tccutil reset ScreenCapture app.macsnip.MacSnip` yourself.

*Analyze Image File…* reads only the file you choose.

Protected (DRM) content is blanked by macOS and appears black. MacSnip does not try to circumvent this.
