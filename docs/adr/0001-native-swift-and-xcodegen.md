# ADR 0001: Native Swift app, generated Xcode project

Status: accepted (2026-11-28)

## Context

MacSnip needs overlays, global shortcuts and screen capture, should be small, and is developed mainly in VS Code.

## Decision

Swift 6 with complete concurrency checking, AppKit plus SwiftUI, macOS 14 minimum, no third-party dependencies.
The Xcode project is generated from `project.yml` with XcodeGen and built with `xcodebuild`. AppKit entry point
and `NSStatusItem`, because all windows are created on demand and the menu bar title shows the countdown.

## Alternatives

Electron or another web stack (size, no native capture); Swift Package Manager only (no app bundle, assets and
test host out of the box); committing the Xcode project (merge conflicts).

## Consequences

Full Xcode is required. Linux containers can only run repository checks. The project file is never committed.
