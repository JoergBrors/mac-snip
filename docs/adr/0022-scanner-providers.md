# ADR 0022: Scanner providers

Status: accepted (2026-11-29)

## Context

Documents should be scanned from any manufacturer's USB or network scanner and processed locally. MacSnip so far
opens no network connections and has no dependencies. A real network device available during development (Samsung
M267x/287x) advertised no eSCL/AirScan service, was not listed by an ImageCaptureCore probe, and answered SANE's
`xerox_mfp` backend.

## Decision

- **Interface:** `ScannerProvider` (availability, discovery, capabilities, scan with progress and cancellation).
  `ScannerRegistry` queries all providers, removes duplicates by normalized name in favour of the higher priority.
  A new protocol is one new provider added to the list in `AppCoordinator`.
- **ImageCaptureCore** (priority 20): scanners macOS supports, including AirScan devices and installed drivers.
- **SANE** (priority 10, optional): an installed `scanimage` is run as a separate process with an argument array,
  a minimal environment and time limits. Capabilities are parsed from its option list. A manual device (backend name
  and configuration line) is written to MacSnip's own `SANE_CONFIG_DIR`; the system configuration stays untouched.
- **Areas and paper:** the area is read per source. Paper *automatic* (default) is the whole glass, or for a feeder
  the regional paper length (A4, or Letter in the US, Canada and Mexico); the feeder width is never limited.
- **Documents:** automatic rotation; optional crop and perspective correction when a sheet is clearly distinct from
  its background; searchable PDF with invisible Vision text. Pages enter the image history and analysis.
- **Files:** transferred scans live in a private temporary folder only until loaded.
- **Shortcut:** ⌃⌥J opens the window; while open, it scans.

## Evaluated

| Option | Result |
| --- | --- |
| ImageCaptureCore | used; native, no dependency |
| eSCL / AirScan | covered only through macOS; no own client |
| WSD / WS-Scan | not implemented; only where macOS or a SANE backend supports it |
| Own Bonjour / WS-Discovery | not implemented; discovery is done by macOS and SANE |
| SANE | used optionally |

Own eSCL or WSD clients would make MacSnip open network connections and parse untrusted network data itself. That
needs an explicit decision.

## Licensing

SANE backends are distributed under the GPL, several with a linking exception. MacSnip neither links, bundles,
downloads nor installs them; it starts a program the user installed. Shipping SANE with MacSnip would need a new
licence review. Installation guidance is a command shown to the user.

## Consequences

- macOS may ask for local network access.
- SANE reports no connection events; the user searches again.
- Behaviour depends on backends MacSnip does not control.
