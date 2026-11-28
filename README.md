# MacSnip

A lightweight, native macOS screenshot tool for the menu bar. Press **⌥W**, drag a region, paste with **⌘V**.

- Region, window, screen, all-screens and repeat-last capture (ScreenCaptureKit)
- Delayed capture (0–60 s) that starts after the selection, so menus and tooltips can be captured
- Clipboard and file output (PNG, JPEG, TIFF, HEIC) configured independently
- Optional preview thumbnail and metadata-only history, launch at login
- English and German; no network access, telemetry or third-party dependencies

Requirements: macOS 14 or newer. Built for Apple Silicon; a Universal Binary is optional.

## Build, install, launch

```bash
brew install xcodegen        # once; full Xcode is also required
make bootstrap               # check the environment
make test                    # unit and integration tests
make install                 # Release build, installed into /Applications (or ~/Applications)
open /Applications/MacSnip.app
```

On first launch, grant **Screen Recording** permission, then quit and reopen MacSnip.

| Command | Result |
| --- | --- |
| `make generate` | generate `MacSnip.xcodeproj` |
| `make build` / `make run` | Debug build in `build.noindex/` / build and launch |
| `make release` | Release build `dist/MacSnip.app` |
| `make dmg` | `dist/MacSnip-1.0.0-arm64.dmg` plus SHA-256 |
| `UNIVERSAL=1 make dmg` | Universal DMG (arm64 and x86_64) |
| `make notarize` | notarize, if credentials are configured |
| `make validate` / `make docker-check` | repository checks, native or in Docker |
| `make clean` | remove build output |

## Signing

By default the app is **ad-hoc signed** and not notarized: suitable for your own Mac, rejected by Gatekeeper
elsewhere. macOS ties the Screen Recording permission to the signature, so after a rebuild you may need to
grant it again. A stable identity avoids this:

The build scripts automatically use an **Apple Development** certificate, or a self-signed code signing
certificate named **MacSnip Local**, if one is in your keychain. Create either one once:

- Xcode → Settings → Accounts → your Apple ID → Manage Certificates → + → Apple Development, or
- Keychain Access → Certificate Assistant → Create a Certificate: name `MacSnip Local`, type *Code Signing*.

Then run `make install`, reset the old permission entry once with
`tccutil reset ScreenCapture app.macsnip.MacSnip`, and grant it again.
`CODESIGN_IDENTITY` overrides the automatic choice (`-` forces ad-hoc).

## Documentation

[User guide](docs/USER-GUIDE.md) · [Architecture](docs/ARCHITECTURE.md) · [Development](docs/DEVELOPMENT.md) ·
[Testing](docs/TESTING.md) · [Permissions](docs/PERMISSIONS.md) · [Security](docs/SECURITY.md) ·
[Releases](docs/RELEASE.md) · [Decisions (ADR)](docs/adr/README.md) ·
[Status and known limitations](IMPLEMENTATION_STATUS.md)

MIT License.
