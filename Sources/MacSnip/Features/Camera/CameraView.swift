import AppKit
@preconcurrency import AVFoundation
import SwiftUI

/// Live picture of the running session.
private struct CameraPreview: NSViewRepresentable {
    let session: AVCaptureSession

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        layer.backgroundColor = NSColor.black.cgColor
        view.layer = layer
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {}
}

/// A button whose menu macOS fills with "Take Photo" and "Scan Documents" of nearby devices.
final class DeviceImportButton: NSButton, NSServicesMenuRequestor {
    var onImport: ([ImageBox]) -> Void = { _ in }

    override var acceptsFirstResponder: Bool { true }

    func showMenu() {
        window?.makeFirstResponder(self) // the menu asks the responder chain who can take the picture
        let menu = NSMenu()
        let item = NSMenuItem(title: L10n.t("camera.importHint"), action: nil, keyEquivalent: "")
        item.identifier = NSMenuItem.importFromDeviceIdentifier
        menu.addItem(item)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.height + 4), in: self)
    }

    override func validRequestor(forSendType sendType: NSPasteboard.PasteboardType?,
                                 returnType: NSPasteboard.PasteboardType?) -> Any? {
        if sendType == nil, let returnType,
           DeviceImport.acceptedTypes.contains(returnType) || NSImage.imageTypes.contains(returnType.rawValue) {
            return self
        }
        return super.validRequestor(forSendType: sendType, returnType: returnType)
    }

    nonisolated func readSelection(from pasteboard: NSPasteboard) -> Bool {
        let images = DeviceImport.images(from: pasteboard)
        guard !images.isEmpty else { return false }
        MainActor.assumeIsolated { onImport(images) }
        return true
    }
}

private struct DeviceImportControl: NSViewRepresentable {
    let onImport: ([ImageBox]) -> Void

    func makeNSView(context: Context) -> DeviceImportButton {
        let button = DeviceImportButton(title: L10n.t("camera.import"), target: nil, action: nil)
        button.bezelStyle = .rounded
        button.target = context.coordinator
        button.action = #selector(Coordinator.show(_:))
        return button
    }

    func updateNSView(_ button: DeviceImportButton, context: Context) { button.onImport = onImport }
    func makeCoordinator() -> Coordinator { Coordinator() }

    @MainActor final class Coordinator: NSObject {
        @objc func show(_ sender: DeviceImportButton) { sender.showMenu() }
    }
}

struct CameraView: View {
    @ObservedObject var model: CameraSessionModel
    let session: AVCaptureSession?
    let onImport: ([ImageBox]) -> Void
    let analyze: (CameraShot) -> Void
    let export: ([CameraShot]) -> Void
    let openPrivacySettings: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Picker(L10n.t("camera.device"), selection: Binding(
                    get: { model.selected?.id ?? "" }, set: { id in Task { await model.select(id) } })) {
                    if model.devices.isEmpty { Text(L10n.t("camera.none")).tag("") }
                    ForEach(model.devices) { Text("\($0.name) (\(L10n.t($0.kind.titleKey)))").tag($0.id) }
                }
                .disabled(model.isBusy || model.devices.isEmpty)
                Button { Task { await model.rescan() } } label: { Image(systemName: "arrow.clockwise") }
                    .help(L10n.t("camera.rescan")).accessibilityLabel(L10n.t("camera.rescan"))
                    .disabled(model.isBusy)
                DeviceImportControl(onImport: onImport).fixedSize()
            }
            availability
            if let notice = model.notice {
                Label(notice, systemImage: "arrow.triangle.2.circlepath").font(.callout)
            }
            stage.frame(minHeight: 340)
            if let size = model.capabilities {
                Text(size.photoSize.map { L10n.t("camera.photoSize", Int($0.width), Int($0.height)) }
                    ?? L10n.t("camera.videoOnly", Int(size.videoSize.width), Int(size.videoSize.height)))
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Picker(L10n.t("settings.delay"), selection: $model.delaySeconds) {
                    ForEach(CaptureDelay.presets, id: \.self) {
                        Text($0 == 0 ? L10n.t("delay.none") : L10n.t("delay.seconds", $0)).tag($0)
                    }
                }.fixedSize()
                Toggle(L10n.t("camera.live"), isOn: $model.liveEnabled)
                Toggle(L10n.t("camera.batch"), isOn: $model.batchMode).disabled(model.isBusy)
                Spacer()
                Button(buttonTitle) { model.trigger() }
                    .keyboardShortcut(.space, modifiers: [])
                    .buttonStyle(.borderedProminent)
                    .disabled(!(model.state == .ready || isCounting))
            }
            if model.liveEnabled { liveText }
            if !model.batch.isEmpty { batchStrip }
        }
        .padding(14)
        .frame(minWidth: 640)
    }

    private var availability: some View {
        let listed = CameraStatus.guidance(authorization: model.state == .permissionDenied ? .denied : .authorized,
                                           devices: model.devices)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(model.state == .ready ? .green : model.state == .interrupted ? .orange : .gray)
                    .frame(width: 9, height: 9).accessibilityHidden(true)
                Text(L10n.t(model.state == .ready ? "camera.indicator.ready"
                    : model.state == .interrupted ? "camera.indicator.interrupted" : "camera.indicator.inactive"))
                if model.preferredIsMissing { Text(L10n.t("camera.indicator.preferredMissing")).foregroundStyle(.orange) }
                Spacer()
            }
            .font(.caption)
            if !listed.isEmpty {
                DisclosureGroup(L10n.t("camera.help.title")) { CameraGuidanceList(keys: listed) }.font(.caption)
            }
        }
    }

    private var isCounting: Bool { if case .countingDown = model.state { true } else { false } }
    private var buttonTitle: String { L10n.t(isCounting ? "countdown.cancel" : "camera.capture") }

    private var stage: some View {
        ZStack {
            Color.black
            if let session, model.isOpen, model.capabilities != nil { CameraPreview(session: session) }
            switch model.state {
            case .requestingPermission: message("camera.requesting")
            case .starting: ProgressView().controlSize(.large)
            case .noCamera: message("camera.noneHelp")
            case .interrupted:
                VStack(spacing: 10) {
                    ProgressView().controlSize(.large)
                    message("camera.interrupted")
                    Button(L10n.t("camera.retry")) { Task { await model.retry() } }
                }
                .padding().background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 10))
            case .permissionDenied:
                VStack(spacing: 10) {
                    message("camera.denied")
                    Button(L10n.t("permission.openSettings"), action: openPrivacySettings)
                }
            case .countingDown(let n):
                Text("\(n)").font(.system(size: 90, weight: .bold, design: .rounded)).foregroundStyle(.white).shadow(radius: 8)
            case .capturing: ProgressView().controlSize(.large)
            case .failed(let text):
                VStack(spacing: 10) {
                    Text(text).foregroundStyle(.white).padding(.horizontal)
                    Button(L10n.t("camera.retry")) { Task { await model.retry() } }
                }
            case .ready, .closed: EmptyView()
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    private func message(_ key: String) -> some View {
        Text(L10n.t(key)).foregroundStyle(.white).multilineTextAlignment(.center).padding()
    }

    private var liveText: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(model.live.codes, id: \.self) { Text($0).bold() }
                Text(model.live.text.isEmpty ? L10n.t("camera.liveEmpty") : model.live.text)
            }
            .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 70)
    }

    private var batchStrip: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(L10n.t("camera.batchCount", model.batch.count))
                Spacer()
                Button(L10n.t("export.action")) { export(model.batch) }
            }
            ScrollView(.horizontal) {
                HStack {
                    ForEach(model.batch) { shot in
                        VStack(spacing: 2) {
                            Button { analyze(shot) } label: {
                                Image(nsImage: NSImage(cgImage: shot.box.image, size: .zero))
                                    .resizable().scaledToFit().frame(width: 90, height: 60)
                            }
                            .buttonStyle(.plain).help(L10n.t("camera.openAnalysis"))
                            Button(L10n.t("settings.history.remove")) { model.removeFromBatch(shot.id) }
                                .font(.caption2)
                        }
                    }
                }
            }
        }
    }
}
