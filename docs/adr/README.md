# Architecture decision records

| ADR | Decision | Status |
| --- | --- | --- |
| [0001](0001-native-swift-and-xcodegen.md) | Native Swift app, generated Xcode project | accepted  |
| [0002](0002-screencapturekit-and-coordinates.md) | ScreenCaptureKit and a single coordinate convention | accepted  |
| [0003](0003-global-shortcut.md) | Global shortcut with Carbon, default Control+Option+W | accepted  |
| [0004](0004-delayed-capture.md) | Capture after the countdown, with a visible frame | accepted  |
| [0005](0005-settings-storage-history.md) | Local storage for settings, files and history | accepted  |
| [0006](0006-no-app-sandbox.md) | No App Sandbox, Hardened Runtime for releases | accepted  |
| [0007](0007-stable-signing-identity.md) | Stable signing identity for local builds | accepted  |
| [0008](0008-tag-driven-releases.md) | Releases only from version tags | accepted  |
| [0009](0009-distribution-certificate.md) | Distribute with Developer ID and notarization | accepted as target  |
| [0010](0010-build-output-location.md) | Keep intermediate app bundles out of Spotlight | accepted  |
| [0011](0011-separate-debug-identifier.md) | Separate bundle identifier for Debug builds | accepted |
| [0012](0012-image-library-and-on-device-analysis.md) | Opt-in image library with on-device analysis | accepted |
| [0013](0013-release-pipeline-and-homebrew.md) | One release pipeline and Homebrew tap | accepted |
| [0014](0014-tag-triggers-full-release.md) | A version tag triggers the complete release | accepted |

New decisions get the next number with Context, Decision, Alternatives and Consequences. Superseded records
are kept and marked.
