import AppKit

@MainActor
protocol ClipboardServicing: AnyObject {
    /// PNG and TIFF are both written so Word, Outlook, Teams, Slack, VS Code, browsers and Preview can paste.
    func copyImage(png: Data, tiff: Data) throws
    func copyFilePath(_ url: URL) throws
    func copyFileURL(_ url: URL) throws
    func copyText(_ text: String) throws
}

@MainActor
final class ClipboardService: ClipboardServicing {
    private let pasteboard: NSPasteboard
    /// Change counter after MacSnip's own last write, so the clipboard history does not record it again.
    private(set) var ownChangeCount = -1
    init(pasteboard: NSPasteboard = .general) { self.pasteboard = pasteboard }

    /// All data is prepared by the caller first; the pasteboard is only cleared once we are about to
    /// write, so a failed capture/encode never wipes the user's clipboard.
    func copyImage(png: Data, tiff: Data) throws {
        guard !png.isEmpty, !tiff.isEmpty else { throw ClipboardError.writeFailed }
        pasteboard.clearContents()
        let okPNG = pasteboard.setData(png, forType: .png)
        let okTIFF = pasteboard.setData(tiff, forType: .tiff)
        guard okPNG || okTIFF else { throw ClipboardError.writeFailed }
        ownChangeCount = pasteboard.changeCount
    }

    func copyFilePath(_ url: URL) throws {
        pasteboard.clearContents()
        guard pasteboard.setString(url.path, forType: .string) else { throw ClipboardError.writeFailed }
        ownChangeCount = pasteboard.changeCount
    }

    func copyText(_ text: String) throws {
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else { throw ClipboardError.writeFailed }
        ownChangeCount = pasteboard.changeCount
    }

    func copyFileURL(_ url: URL) throws {
        pasteboard.clearContents()
        guard pasteboard.writeObjects([url as NSURL]) else { throw ClipboardError.writeFailed }
        pasteboard.setString(url.path, forType: .string)
        ownChangeCount = pasteboard.changeCount
    }
}
