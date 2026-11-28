import AppKit
import SwiftUI

/// Shortcut recorder control. It only sees key events while it is the focused first responder
/// in MacSnip's own settings window; nothing is observed globally.
struct HotkeyRecorder: NSViewRepresentable {
    var shortcut: Shortcut
    var onChange: (Shortcut) -> Void
    var onRecordingChanged: (Bool) -> Void

    func makeNSView(context: Context) -> RecorderView {
        let v = RecorderView()
        v.setAccessibilityRole(.button)
        v.setAccessibilityLabel(L10n.t("settings.shortcut"))
        return v
    }

    func updateNSView(_ v: RecorderView, context: Context) {
        v.shortcut = shortcut
        v.onChange = onChange
        v.onRecordingChanged = onRecordingChanged
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.command) { m |= Shortcut.command }
        if flags.contains(.shift) { m |= Shortcut.shift }
        if flags.contains(.option) { m |= Shortcut.option }
        if flags.contains(.control) { m |= Shortcut.control }
        return m
    }
}

final class RecorderView: NSView {
    var shortcut = Shortcut.defaultShortcut { didSet { needsDisplay = true; setAccessibilityValue(shortcut.localizedDisplayString) } }
    var onChange: ((Shortcut) -> Void)?
    var onRecordingChanged: ((Bool) -> Void)?
    private(set) var isRecording = false { didSet { if oldValue != isRecording { needsDisplay = true; onRecordingChanged?(isRecording) } } }

    override var acceptsFirstResponder: Bool { true }
    override var intrinsicContentSize: NSSize { NSSize(width: 170, height: 26) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        isRecording = true
    }

    override func resignFirstResponder() -> Bool {
        isRecording = false
        return super.resignFirstResponder()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard isRecording else { return false }
        handle(event)
        return true
    }

    override func keyDown(with event: NSEvent) {
        if !isRecording {
            if event.keyCode == 49 || event.keyCode == 36 { isRecording = true } else { super.keyDown(with: event) }
            return
        }
        handle(event)
    }

    private func handle(_ event: NSEvent) {
        if event.keyCode == 53 { isRecording = false; return } // Escape cancels
        let candidate = Shortcut(keyCode: UInt32(event.keyCode),
                                 modifiers: HotkeyRecorder.carbonModifiers(from: event.modifierFlags))
        guard candidate.isValid else { NSSound.beep(); return }
        isRecording = false
        onChange?(candidate)
    }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: r, xRadius: 6, yRadius: 6)
        (isRecording ? NSColor.controlAccentColor.withAlphaComponent(0.15) : NSColor.controlBackgroundColor).setFill()
        path.fill()
        (isRecording ? NSColor.controlAccentColor : NSColor.separatorColor).setStroke()
        path.lineWidth = isRecording ? 2 : 1
        path.stroke()
        let text = isRecording ? L10n.t("settings.shortcut.recording") : shortcut.localizedDisplayString
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.labelColor,
        ]
        let s = NSAttributedString(string: text, attributes: attrs)
        let size = s.size()
        s.draw(at: NSPoint(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2))
    }
}
