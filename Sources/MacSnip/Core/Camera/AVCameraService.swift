@preconcurrency import AVFoundation
import CoreImage
import Foundation

/// AVFoundation implementation. All session work happens on one serial queue.
final class AVCameraService: NSObject, CameraProviding, @unchecked Sendable {
    /// Shared with the preview layer.
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "app.macsnip.camera")
    private let frameQueue = DispatchQueue(label: "app.macsnip.camera.frames")
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private let lock = NSLock()
    private var frame: CVPixelBuffer?
    private var photoDelegate: PhotoDelegate?
    private var observers: [NSObjectProtocol] = []
    static let photoTimeout: Duration = .seconds(8)

    /// Lists cameras without activating any of them; its `devices` is key-value observable.
    private lazy var discovery = AVCaptureDevice.DiscoverySession(
        deviceTypes: [.continuityCamera, .deskViewCamera, .builtInWideAngleCamera, .external],
        mediaType: .video, position: .unspecified)
    private var devicesObservation: NSKeyValueObservation?

    func authorization() -> CameraAuthorization {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        default: .denied
        }
    }

    func requestAccess() async -> Bool { await AVCaptureDevice.requestAccess(for: .video) }

    func devices() -> [CameraDevice] {
        discovery.devices.map { device in
            let kind: CameraKind = if device.deviceType == .deskViewCamera { .deskView }
                else if device.isContinuityCamera { .continuity }
                else if device.deviceType == .builtInWideAngleCamera { .builtIn }
                else { .external }
            return CameraDevice(id: device.uniqueID, name: device.localizedName, kind: kind)
        }
    }

    func observeDevices(_ handler: @escaping @Sendable () -> Void) {
        stopObserving()
        // Connected and disconnected cameras (including a nearby iPhone) change the discovery session's list.
        devicesObservation = discovery.observe(\.devices) { _, _ in handler() }
        observers.append(NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
                self?.lock.withLock { self?.frame = nil } // never deliver a picture from before the failure
                handler()
            })
    }

    func stopObserving() {
        devicesObservation?.invalidate()
        devicesObservation = nil
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
    }

    func start(deviceID: String) async throws -> CameraCapabilities {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try self.configure(deviceID) }) }
        }
    }

    private func configure(_ deviceID: String) throws -> CameraCapabilities {
        guard let device = AVCaptureDevice(uniqueID: deviceID), device.isConnected else { throw CameraError.unavailable }
        let input = try AVCaptureDeviceInput(device: device)
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            throw CameraError.cannotConfigure
        }
        session.addInput(input)
        let hasPhoto = session.canAddOutput(photoOutput)
        if hasPhoto { session.addOutput(photoOutput) }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
        let hasVideo = session.canAddOutput(videoOutput)
        if hasVideo { session.addOutput(videoOutput) }
        session.commitConfiguration()
        guard hasPhoto || hasVideo else { throw CameraError.cannotConfigure }

        var photoSize: CGSize?
        if hasPhoto {
            photoOutput.maxPhotoQualityPrioritization = .quality
            if let largest = device.activeFormat.supportedMaxPhotoDimensions
                .max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
                photoOutput.maxPhotoDimensions = largest
                photoSize = CGSize(width: Int(largest.width), height: Int(largest.height))
            }
        }
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        applyRotation(to: videoOutput)
        session.startRunning()
        guard session.isRunning else { throw CameraError.cannotConfigure }
        let video = CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
        return CameraCapabilities(photoSize: photoSize,
                                  videoSize: CGSize(width: Int(video.width), height: Int(video.height)))
    }

    private func applyRotation(to output: AVCaptureOutput) {
        guard let angle = rotation?.videoRotationAngleForHorizonLevelCapture,
              let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle)
        else { return }
        connection.videoRotationAngle = angle
    }

    func capturePhoto() async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                guard self.session.isRunning, self.session.outputs.contains(self.photoOutput),
                      self.photoOutput.connection(with: .video) != nil else {
                    return continuation.resume(throwing: CameraError.noImage)
                }
                self.applyRotation(to: self.photoOutput)
                let delegate = PhotoDelegate(continuation)
                self.photoDelegate = delegate
                let settings = AVCapturePhotoSettings()
                settings.photoQualityPrioritization = .quality
                settings.maxPhotoDimensions = self.photoOutput.maxPhotoDimensions
                self.photoOutput.capturePhoto(with: settings, delegate: delegate)
                // Some devices never answer: give up, so that the video frame can be used instead.
                Task {
                    try? await Task.sleep(for: Self.photoTimeout)
                    delegate.finish(.failure(CameraError.noImage))
                }
            }
        }
    }

    func latestFrame() async -> CGImage? {
        let buffer = lock.withLock { frame }
        guard let buffer else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        return CIContext().createCGImage(image, from: image.extent)
    }

    func stop() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                if self.session.isRunning { self.session.stopRunning() }
                self.videoOutput.setSampleBufferDelegate(nil, queue: nil)
                self.session.beginConfiguration()
                self.session.inputs.forEach(self.session.removeInput) // releases the device
                self.session.outputs.forEach(self.session.removeOutput)
                self.session.commitConfiguration()
                self.rotation = nil
                self.lock.withLock { self.frame = nil }
                self.photoDelegate?.finish(.failure(CameraError.interrupted))
                self.photoDelegate = nil
                continuation.resume()
            }
        }
    }
}

extension AVCameraService: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        lock.withLock { frame = buffer }
    }
}

/// Resumes the waiting capture exactly once.
private final class PhotoDelegate: NSObject, AVCapturePhotoCaptureDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Data, Error>?

    init(_ continuation: CheckedContinuation<Data, Error>) { self.continuation = continuation }

    func finish(_ result: Result<Data, Error>) {
        let waiting = lock.withLock { () -> CheckedContinuation<Data, Error>? in
            defer { continuation = nil }
            return continuation
        }
        waiting?.resume(with: result)
    }

    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let data = photo.fileDataRepresentation(), error == nil { finish(.success(data)) }
        else { finish(.failure(error ?? CameraError.noImage)) }
    }
}
