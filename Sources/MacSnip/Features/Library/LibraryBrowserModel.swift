import AppKit
import ImageIO

@MainActor
final class LibraryBrowserModel: ObservableObject {
    @Published private(set) var items: [ArchivedImage] = []
    @Published var query = ""
    /// Incremented to move the keyboard focus into the search field.
    @Published private(set) var searchRequests = 0
    @Published var source: ImageSource?
    @Published var category: ContentCategory?
    @Published var trait: AnalysisTrait?
    @Published var selection: UUID? { didSet { if oldValue != selection { loadPreview() } } }
    @Published private(set) var thumbnails: [UUID: NSImage] = [:]
    @Published private(set) var preview: NSImage?
    @Published private(set) var busy: Set<UUID> = []
    @Published var message: String?

    private let sharing: ShareController
    private let library: ImageLibraryStoring
    private let librarian: LibraryService
    private let clipboard: ClipboardServicing
    private let encoder: ImageEncoding

    init(library: ImageLibraryStoring, librarian: LibraryService, clipboard: ClipboardServicing,
         encoder: ImageEncoding, sharing: ShareController) {
        self.sharing = sharing
        self.library = library
        self.librarian = librarian
        self.clipboard = clipboard
        self.encoder = encoder
    }

    var filtered: [ArchivedImage] {
        let candidates = items.filter {
            (source == nil || $0.source == source) && (category == nil || $0.analysis?.category == category)
                && matchesTrait($0)
        }
        return SmartSearch.rank(candidates, query: query) // best matches first
    }

    func focusSearch() { searchRequests += 1 }

    private func matchesTrait(_ item: ArchivedImage) -> Bool {
        guard let trait else { return true }
        return trait.applies(to: item.analysis?.advanced)
    }

    func anonymize(_ item: ArchivedImage) {
        Task {
            guard let image = await fullImage(item) else { return }
            await Anonymizer(encoder: encoder, clipboard: clipboard).run(image)
        }
    }

    var selected: ArchivedImage? { items.first { $0.id == selection } }
    var usedBytes: Int64 { items.reduce(0) { $0 + $1.byteSize } }

    func reload() async {
        items = await library.all()
        let ids = Set(items.map(\.id))
        thumbnails = thumbnails.filter { ids.contains($0.key) }
        for item in items where thumbnails[item.id] == nil {
            let url = await library.thumbnailURL(for: item)
            thumbnails[item.id] = NSImage(contentsOf: url)
        }
        if let selection, !ids.contains(selection) { self.selection = nil }
        if selection == nil { selection = filtered.first?.id }
    }

    private func loadPreview() {
        preview = nil
        guard let item = selected else { return }
        Task {
            let url = await library.imageURL(for: item)
            if selection == item.id { preview = NSImage(contentsOf: url) }
        }
    }

    private func fullImage(_ item: ArchivedImage) async -> CGImage? {
        let url = await library.imageURL(for: item)
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    func copyImage(_ item: ArchivedImage) {
        Task {
            guard let image = await fullImage(item) else { return }
            do {
                try clipboard.copyImage(png: encoder.encode(image, format: .png, jpegQuality: 1),
                                        tiff: encoder.encode(image, format: .tiff, jpegQuality: 1))
                message = L10n.t("browser.copied")
            } catch { message = error.localizedDescription }
        }
    }

    func copyText(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        message = L10n.t("browser.copied")
    }

    /// Saves a copy where the user chooses; this also writes its metadata file there.
    func export(_ item: ArchivedImage) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff]
        panel.nameFieldStringValue = "MacSnip.png"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            guard let image = await fullImage(item) else { return }
            let format: ImageFormat = switch url.pathExtension.lowercased() {
            case "jpg", "jpeg": .jpeg
            case "tif", "tiff": .tiff
            default: .png
            }
            do {
                try encoder.encode(image, format: format, jpegQuality: 0.9).write(to: url, options: .atomic)
                librarian.record(ImageBox(image: image), source: item.source, mode: item.mode, savedURL: url,
                                 date: item.date)
            } catch { message = error.localizedDescription }
        }
    }

    /// Uses the saved file for the picture if there is one, otherwise a temporary PNG of the history copy.
    func share(_ item: ArchivedImage, action: ShareAction) {
        guard !busy.contains(item.id) else { return }
        busy.insert(item.id)
        let window = NSApp.keyWindow
        Task {
            defer { busy.remove(item.id) }
            guard let image = await fullImage(item) else { return }
            let saved = item.savedPath.flatMap {
                FileManager.default.fileExists(atPath: $0) ? URL(fileURLWithPath: $0) : nil
            }
            await sharing.perform(action, image: ImageBox(image: image), file: saved, analysis: item.analysis,
                                  date: item.date) { window?.contentView }
            if action == .copyText || action == .copyDescription { message = L10n.t("browser.copied") }
        }
    }

    func open(_ item: ArchivedImage) {
        Task { NSWorkspace.shared.open(await library.imageURL(for: item)) }
    }

    func reveal(_ item: ArchivedImage) {
        Task {
            let saved = item.savedPath.flatMap {
                FileManager.default.fileExists(atPath: $0) ? URL(fileURLWithPath: $0) : nil
            }
            let url: URL
            if let saved { url = saved } else { url = await library.imageURL(for: item) }
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    func reanalyze(_ item: ArchivedImage) {
        guard !busy.contains(item.id) else { return }
        busy.insert(item.id)
        Task {
            if let image = await fullImage(item) { await librarian.reanalyze(item, image: ImageBox(image: image)) }
            busy.remove(item.id)
        }
    }

    func remove(_ item: ArchivedImage) {
        Task { await library.remove(id: item.id); await reload() }
    }

    func clear() {
        Task { await library.clear(); await reload() }
    }
}
