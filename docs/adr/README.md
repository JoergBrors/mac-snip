# Architecture decision records

| ADR | Decision | Status |
| --- | --- | --- |
| [0001](0001-native-swift-and-xcodegen.md) | Native Swift app, generated Xcode project | accepted |
| [0002](0002-screencapturekit-and-coordinates.md) | ScreenCaptureKit and a single coordinate convention | accepted |
| [0003](0003-global-shortcut.md) | Global shortcuts with Carbon | accepted, extended by 0015 |
| [0004](0004-delayed-capture.md) | Capture after the countdown, with a visible frame | accepted |
| [0005](0005-settings-storage-history.md) | Local storage for settings and files | accepted, history superseded by 0012 |
| [0006](0006-no-app-sandbox.md) | No App Sandbox, Hardened Runtime for releases | accepted |
| [0007](0007-stable-signing-identity.md) | Stable signing identity for local builds | accepted, changed by 0011 |
| [0008](0008-tag-driven-releases.md) | Releases only from version tags | superseded by 0013 and 0014 |
| [0009](0009-distribution-certificate.md) | Distribute with Developer ID and notarization | accepted |
| [0010](0010-build-output-location.md) | Keep intermediate app bundles out of Spotlight | accepted |
| [0011](0011-separate-debug-identifier.md) | Separate bundle identifier for Debug builds | accepted |
| [0012](0012-image-library-and-on-device-analysis.md) | Opt-in image library with on-device analysis | accepted, extended by 0016 and 0017 |
| [0013](0013-release-pipeline-and-homebrew.md) | One release pipeline and Homebrew tap | accepted, amended by 0014 |
| [0014](0014-tag-triggers-full-release.md) | A version tag triggers the complete release | accepted |
| [0015](0015-global-shortcuts-per-action.md) | One global shortcut per function | accepted |
| [0016](0016-on-demand-actions-and-smart-search.md) | On-demand text extraction, analysis and smart search | accepted |
| [0017](0017-advanced-on-device-analysis.md) | Advanced on-device image analysis with provenance | accepted |
| [0018](0018-orientation-codes-and-hardware-inventory.md) | Orientation, codes and hardware inventory | accepted |
| [0019](0019-camera-and-continuity-camera.md) | Camera and Continuity Camera | accepted |
| [0020](0020-wireless-camera-resilience.md) | Wireless camera resilience | accepted |
| [0021](0021-camera-monitoring-and-notifications.md) | Camera monitoring and notifications | accepted |
| [0022](0022-scanner-providers.md) | Scanner providers | accepted |

New decisions get the next number with Context, Decision, Alternatives and Consequences. Superseded records
are kept and marked.
