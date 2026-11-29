# Product positioning

## English

**Tagline:** Capture anything. Find everything. Keep it private.

**GitHub About (suggested):** Open-source native macOS screenshot and image intelligence app with local OCR, Apple Intelligence, searchable history, camera and scanner input.

**One-line listing:** MacSnip turns screenshots, photos and scans into searchable information using local OCR and optional on-device AI.

**Long description:** MacSnip is a native macOS menu bar utility for capturing and rediscovering visual information. Capture a region or window, extract text, search your optional image history, and generate structured metadata with supported Apple Intelligence features. Camera and scanner inputs bring physical documents and equipment labels into the same workflow. Hardware inventory extraction supports CSV and JSON export. The app is MIT-licensed and distributed through GitHub Releases and a dedicated Homebrew tap.

## Deutsch

**Claim:** Alles erfassen. Schnell wiederfinden. Lokal verarbeiten.

**Kurzbeschreibung:** MacSnip ist ein quelloffenes, natives macOS-Screenshot-Tool mit lokaler Texterkennung, optionaler KI-Analyse, durchsuchbarer Bildhistorie sowie Kamera- und Scannerintegration.

**Langbeschreibung:** MacSnip macht aus Screenshots, Fotos und Scans durchsuchbare Informationen. Die Anwendung unterstützt lokale OCR, strukturierte Metadaten und auf kompatiblen Macs Apple Intelligence. Besonders für IT-Dokumentation, Support und die Erfassung von Geräteetiketten bietet sie einen durchgängigen Workflow. Die Bildanalyse benötigt keinen Cloud-KI-Dienst.

## Audience and evidence

- IT support: capture error messages and retrieve them via OCR search.
- Developers: capture diagnostic information and extract text.
- IT inventory: read labels and export results; verify extracted identifiers manually.
- Privacy-conscious Mac users: optional history and local image analysis.

## Claim guardrails

- macOS 14+ is the documented requirement; older OS behavior is not fully verified.
- Published DMG targets Apple Silicon; do not advertise an available Intel binary.
- Apple Intelligence features depend on hardware, OS, settings and language availability.
- Camera and scanner features are implemented but real-device coverage remains limited.
- Optional scanner backends or network devices may use the local network.
- AI output can be wrong; anonymization is not guaranteed to detect every sensitive element.
- Do not claim universal scanner compatibility, guaranteed privacy or superior competitor performance.

Source: [implementation status](../IMPLEMENTATION_STATUS.md) and [README](../README.md).
