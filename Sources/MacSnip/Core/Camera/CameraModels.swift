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

enum CameraError: Error, Equatable {
    case unavailable, cannotConfigure, noImage, interrupted
}

/// The operating-system side of the camera; mocked in tests. Nothing is activated before `start`.
protocol CameraProviding: AnyObject, Sendable {
    func authorization() -> CameraAuthorization
    func requestAccess() async -> Bool
    func devices() -> [CameraDevice]
    /// Calls `handler` when cameras appear or disappear, until `stopObserving`.
    func observeDevices(_ handler: @escaping @Sendable () -> Void)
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
