# Development

## Native macOS (required for building)

Full Xcode (not only Command Line Tools), XcodeGen, macOS 14+. Developed with Xcode 27.2, Swift 6.4.2.
Run `make bootstrap`, then `make build`, `make run`, `make test`.

In VS Code, install the recommended extensions. Tasks are under *Tasks: Run Task* (`MacSnip: …`);
To debug, set a breakpoint, open *Run and Debug*, choose *MacSnip: Debug* and press F5: running instances are
quit, a Debug build is made and launched under `lldb-dap`. *MacSnip: Attach* attaches to an already running
Debug build. A Debug build is signed differently from the installed app, so Screen Recording may have to be
granted separately (macOS may attribute it to VS Code when launched by the debugger). For SourceKit-LSP completion with an Xcode project,
generate a `buildServer.json` with the optional tool `xcode-build-server`:
`xcode-build-server config -project MacSnip.xcodeproj -scheme MacSnip`.

Intermediate output goes to `build.noindex/`, so Spotlight does not list it. `make install` removes
`dist/MacSnip.app` afterwards, leaving one launchable copy. Eject mounted MacSnip DMGs after use.

## Docker / Dev Container (tooling only)

`make docker-check` runs ShellCheck, JSON/plist and localization checks and Markdown linting in Linux.
It cannot compile the app. There are no Linux Swift tests: the logic uses CoreGraphics geometry types.

## Release

See [RELEASE.md](RELEASE.md).
