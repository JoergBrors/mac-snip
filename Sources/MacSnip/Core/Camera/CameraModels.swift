import CoreGraphics
import CoreMedia
import Foundation

enum CameraKind: String, Equatable, Sendable {
    case continuity, deskView, builtIn, external
    var titleKey: String { "camera.kind.\(rawValue)" }
}

struct CameraDevice: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var kind: CameraKind
}

enum CameraAuthorization: Equatable, Sendable {
    case notDetermined, denied, restricted, authorized
}

/// What the running camera can actually deliver.
struct CameraCapabilities: Equatable, Sendable {
    /// Largest still image in pixels; nil when the device offers no still capture.
    var photoSize: CGSize?
    var videoSize: CGSize
}

/// Events reported by the operating system.
enum CameraEvent: Equatable, Sendable {
    /// A camera was connected or disconnected.
    case devicesChanged
    /// The running camera was suspended or resumed.
    case availabilityChanged
    case interrupted, interruptionEnded, runtimeError
}

/// Values a public API reports about a listed camera. Reading them does not activate it.
struct CameraDiagnostics: Identifiable, Equatable, Sendable {
    var id: String
    var name: String
    var kind: CameraKind
    var modelID: String
    var manufacturer: String
    var isConnected: Bool
    var isSuspended: Bool
    var inUseElsewhere: Bool
    /// The raw `transportType` code; MacSnip does not interpret it.
    var transportCode: String
    var maximumPhoto: CGSize?
    var maximumVideo: CGSize?

    /// Label key and value pairs for display.
    var rows: [(String, String)] {
        func yesNo(_ value: Bool) -> String { L10n.t(value ? "camera.yes" : "camera.no") }
        func size(_ value: CGSize?) -> String { value.map { "\(Int($0.width)) × \(Int($0.height))" } ?? "–" }
        return [("camera.diag.kind", L10n.t(kind.titleKey)), ("camera.diag.model", modelID),
                ("camera.diag.manufacturer", manufacturer.isEmpty ? "–" : manufacturer),
                ("camera.diag.connected", yesNo(isConnected)), ("camera.diag.suspended", yesNo(isSuspended)),
                ("camera.diag.inUse", yesNo(inUseElsewhere)), ("camera.diag.transport", transportCode),
                ("camera.diag.photo", size(maximumPhoto)), ("camera.diag.video", size(maximumVideo))]
    }

    /// A four-character code such as the transport type, as text where printable.
    static func fourCC(_ value: Int32) -> String {
        let bits = UInt32(bitPattern: value)
        let bytes = [24, 16, 8, 0].map { UInt8((bits >> $0) & 0xFF) }
        guard bytes.allSatisfy({ (32...126).contains($0) }) else { return String(value) }
        return String(decoding: bytes, as: UTF8.self)
    }
}

enum CameraError: Error, Equatable {
    case unavailable, cannotConfigure, noImage, interrupted
}

/// The operating-system side of the camera; mocked in tests. Nothing is activated before `start`.
protocol CameraProviding: AnyObject, Sendable {
    func authorization() -> CameraAuthorization
    func requestAccess() async -> Bool
    func devices() -> [CameraDevice]
    /// Reports camera events until `stopObserving`. Does not activate a camera.
    func observeDevices(_ handler: @escaping @Sendable (CameraEvent) -> Void)
    /// Rebuilds the device discovery and keeps observing.
    func rescan()
    func diagnostics() -> [CameraDiagnostics]
    func stopObserving()
    func start(deviceID: String) async throws -> CameraCapabilities
    /// Encoded still image from the photo pipeline, including its metadata.
    func capturePhoto() async throws -> Data
    /// The most recent video frame, upright according to the device; nil if frames stopped arriving.
    func latestFrame() async -> CGImage?
    /// Whether the running camera is available and sends pictures right now.
    func isDelivering() async -> Bool
    func stop() async
}

enum CameraSelection {
    /// The largest of the reported photo sizes; nil when a device reports none.
    static func largest(_ sizes: [CMVideoDimensions]) -> CMVideoDimensions? {
        sizes.filter { $0.width > 0 && $0.height > 0 }
            .max { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }
    }

    /// The remembered camera if present, otherwise an iPhone, then built-in, then external.
    static func choose(from devices: [CameraDevice], remembered: String?) -> CameraDevice? {
        if let match = devices.first(where: { $0.id == remembered }) { return match }
        let order: [CameraKind] = [.continuity, .builtIn, .external, .deskView]
        return order.lazy.compactMap { kind in devices.first { $0.kind == kind } }.first
    }
}
