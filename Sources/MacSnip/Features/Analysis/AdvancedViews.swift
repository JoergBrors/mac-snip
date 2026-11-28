import AppKit
import SwiftUI

/// The advanced results, each group labelled with its provenance.
struct AdvancedSections: View {
    let advanced: AdvancedAnalysis?

    var body: some View {
        if let a = advanced {
            VStack(alignment: .leading, spacing: 10) {
                Text(L10n.t("provenance.note")).font(.caption).foregroundStyle(.secondary)
                if !a.objects.isEmpty {
                    group("advanced.objects", .observed) {
                        ForEach(a.objects, id: \.self) { line(Self.name($0), Self.details($0)) }
                    }
                }
                if !a.scene.isEmpty {
                    group("advanced.scene", .observed) {
                        ForEach(a.scene, id: \.self) {
                            line($0.label, L10n.t("advanced.confidence", Int(($0.confidence * 100).rounded())))
                        }
                    }
                }
                if !a.sensitive.isEmpty {
                    group("advanced.sensitive", .observed) {
                        ForEach(a.sensitive.indices, id: \.self) {
                            line(L10n.t(a.sensitive[$0].kind.titleKey), a.sensitive[$0].masked)
                        }
                    }
                }
                if !a.locations.isEmpty {
                    Text(L10n.t("advanced.locations")).font(.headline)
                    ForEach(a.locations, id: \.self) { hint in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text(hint.place).textSelection(.enabled); badge(hint.provenance) }
                            Text(hint.provenance == .assumption ? hint.basis : L10n.t("location.basis.\(hint.basis)"))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if let i = a.interpretation { assumptions(i) }
                if let metadata = a.fileMetadata {
                    DisclosureGroup {
                        ForEach(metadata.entries, id: \.self) { line("\($0.group) · \($0.key)", $0.value) }
                    } label: {
                        HStack { Text(L10n.t("advanced.metadata")).font(.headline); badge(.metadata) }
                    }
                }
                if !a.unavailable.isEmpty {
                    Text(L10n.t("advanced.unavailable",
                                a.unavailable.map { L10n.t($0.titleKey) }.joined(separator: ", ")))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    @ViewBuilder private func assumptions(_ i: Interpretation) -> some View {
        if !i.landmarks.isEmpty {
            group("advanced.landmarks", .assumption) { ForEach(i.landmarks, id: \.self) { line($0.name, $0.reason) } }
        }
        if !i.logos.isEmpty {
            group("advanced.logos", .assumption) { ForEach(i.logos, id: \.self) { line($0.name, $0.reason) } }
        }
        ForEach([("advanced.context", i.context), ("advanced.symbolism", i.symbolism),
                 ("advanced.descriptionDE", i.descriptionDE ?? ""), ("advanced.descriptionEN", i.descriptionEN ?? "")]
            .filter { !$0.1.isEmpty }, id: \.0) { key, text in
            group(key, .assumption) { Text(text).textSelection(.enabled) }
        }
    }

    static func name(_ object: DetectedObject) -> String {
        object.label.isEmpty ? L10n.t("object.\(object.kind.rawValue)") : object.label
    }

    private static func details(_ object: DetectedObject) -> String {
        let centre = L10n.t("advanced.position", Int(((object.box.x + object.box.width / 2) * 100).rounded()),
                            Int(((object.box.y + object.box.height / 2) * 100).rounded()))
        guard let confidence = object.confidence else { return centre }
        return centre + " · " + L10n.t("advanced.confidence", Int((confidence * 100).rounded()))
    }

    private func badge(_ provenance: Provenance) -> some View {
        Text(L10n.t(provenance.titleKey)).font(.caption2.bold())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background((provenance == .assumption ? Color.orange : provenance == .metadata ? Color.purple : Color.green)
                .opacity(0.2), in: Capsule())
    }

    private func group(_ key: String, _ provenance: Provenance,
                       @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack { Text(L10n.t(key)).font(.headline); badge(provenance) }
            content()
        }
    }

    private func line(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).textSelection(.enabled)
            if !detail.isEmpty { Text(detail).font(.caption).foregroundStyle(.secondary).textSelection(.enabled) }
        }
    }
}

/// Frames of detected objects and sensitive areas over the preview (relative coordinates).
struct BoxOverlay: View {
    let advanced: AdvancedAnalysis?

    var body: some View {
        Canvas { context, size in
            func frame(_ box: RelativeRect, _ color: Color) {
                let rect = CGRect(x: box.x * size.width, y: box.y * size.height,
                                  width: box.width * size.width, height: box.height * size.height)
                context.stroke(Path(rect), with: .color(color), lineWidth: 2)
            }
            for object in advanced?.objects ?? [] { frame(object.box, .green) }
            for finding in advanced?.sensitive ?? [] { if let box = finding.box { frame(box, .red) } }
        }
        .allowsHitTesting(false)
    }
}

/// Creates an anonymized copy on request. The original is never modified, and no metadata file is written.
@MainActor
struct Anonymizer {
    let encoder: ImageEncoding
    let clipboard: ClipboardServicing

    func run(_ image: CGImage) async {
        let box = ImageBox(image: image)
        let findings = await Task.detached(priority: .userInitiated) {
            AdvancedAnalyzer.sensitive(box.image, lines: VisionDetectors.textLines(box.image))
        }.value
        let alert = NSAlert()
        alert.messageText = L10n.t("anonymize.title")
        NSApp.activate()
        guard !findings.isEmpty else {
            alert.informativeText = L10n.t("anonymize.nothing")
            alert.runModal()
            return
        }
        alert.informativeText = L10n.t("anonymize.confirm", findings.count)
        alert.addButton(withTitle: L10n.t("anonymize.save"))
        alert.addButton(withTitle: L10n.t("anonymize.copy"))
        alert.addButton(withTitle: L10n.t("common.cancel"))
        let choice = alert.runModal()
        guard choice != .alertThirdButtonReturn else { return }
        do {
            let result = try Redactor.redact(image, findings: findings)
            if choice == .alertSecondButtonReturn {
                try clipboard.copyImage(png: encoder.encode(result, format: .png, jpegQuality: 1),
                                        tiff: encoder.encode(result, format: .tiff, jpegQuality: 1))
                return
            }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "MacSnip-anonymized.png"
            if panel.runModal() == .OK, let url = panel.url {
                try encoder.encode(result, format: .png, jpegQuality: 1).write(to: url, options: .atomic)
            }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
