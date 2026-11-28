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
    private var frameTime = ContinuousClock.now
    /// Older frames are not delivered: a lost wireless connection must not yield a past picture.
    static let maximumFrameAge: Duration = .seconds(2)
    private var photoDelegate: PhotoDelegate?
    private var observers: [NSObjectProtocol] = []
    static let photoTimeout: Duration = .seconds(8)

    /// Lists cameras without activating any of them; its `devices` is key-value observable.
    private lazy var discovery = AVCameraService.makeDiscovery()
    private var eventHandler: (@Sendable (CameraEvent) -> Void)?
    private var suspensionObservation: NSKeyValueObservation?
    private var devicesObservation: NSKeyValueObservation?

    private static func makeDiscovery() -> AVCaptureDevice.DiscoverySession {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.continuityCamera, .deskViewCamera, .builtInWideAngleCamera, .external],
            mediaType: .video, position: .unspecified)
    }

    private static func kind(of device: AVCaptureDevice) -> CameraKind {
        if device.deviceType == .deskViewCamera { return .deskView }
        if device.isContinuityCamera { return .continuity }
        return device.deviceType == .builtInWideAngleCamera ? .builtIn : .external
    }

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
        discovery.devices.map {
            CameraDevice(id: $0.uniqueID, name: $0.localizedName, kind: Self.kind(of: $0))
        }
    }

    func diagnostics() -> [CameraDiagnostics] {
        func largest(_ sizes: [CMVideoDimensions]) -> CGSize? {
            CameraSelection.largest(sizes).map { CGSize(width: Int($0.width), height: Int($0.height)) }
        }
        return discovery.devices.map { device in
            CameraDiagnostics(
                id: device.uniqueID, name: device.localizedName, kind: Self.kind(of: device), modelID: device.modelID,
                manufacturer: device.manufacturer, isConnected: device.isConnected, isSuspended: device.isSuspended,
                inUseElsewhere: device.isInUseByAnotherApplication,
                transportCode: CameraDiagnostics.fourCC(device.transportType),
                maximumPhoto: largest(device.formats.flatMap(\.supportedMaxPhotoDimensions)),
                maximumVideo: largest(device.formats.map {
                    CMVideoFormatDescriptionGetDimensions($0.formatDescription)
                }))
        }
    }

    func observeDevices(_ handler: @escaping @Sendable (CameraEvent) -> Void) {
        stopObserving()
        lock.withLock { eventHandler = handler }
        // Both the key-value observation and the notifications report changes; receivers tolerate repeats.
        devicesObservation = discovery.observe(\.devices) { _, _ in handler(.devicesChanged) }
        let events: [(Notification.Name, AnyObject?, CameraEvent)] = [
            (AVCaptureDevice.wasConnectedNotification, nil, .devicesChanged),
            (AVCaptureDevice.wasDisconnectedNotification, nil, .devicesChanged),
            (AVCaptureSession.wasInterruptedNotification, session, .interrupted),
            (AVCaptureSession.interruptionEndedNotification, session, .interruptionEnded),
            (AVCaptureSession.runtimeErrorNotification, session, .runtimeError),
        ]
        observers = events.map { name, object, event in
            NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                if event == .runtimeError || event == .interrupted {
                    self?.lock.withLock { self?.frame = nil } // never deliver a picture from before the failure
                }
                handler(event)
            }
        }
    }

    func rescan() {
        discovery = Self.makeDiscovery()
        if let handler = lock.withLock({ eventHandler }) { observeDevices(handler) }
    }

    func stopObserving() {
        lock.withLock { eventHandler = nil }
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
        if session.isRunning { session.stopRunning() }
        lock.withLock { frame = nil } // nothing of the previous camera
        session.beginConfiguration()
        session.inputs.forEach(session.removeInput)
        session.outputs.forEach(session.removeOutput)
        if session.canSetSessionPreset(.photo) { session.sessionPreset = .photo }
        guard session.canAddInput(input) else {
            session.commitConfiguration()
            throw CameraError.cannotConfigure
        }
        session.addInput(input)
        suspensionObservation = device.observe(\.isSuspended) { [weak self] _, _ in
            self?.lock.withLock { self?.eventHandler }?(.availabilityChanged)
        }
        let hasPhoto = session.canAddOutput(photoOutput)
        if hasPhoto { session.addOutput(photoOutput) }
        videoOutput.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: frameQueue)
        let hasVideo = session.canAddOutput(videoOutput)
        if hasVideo { session.addOutput(videoOutput) }
        session.commitConfiguration()
        guard hasPhoto || hasVideo else { throw CameraError.cannotConfigure }

        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        applyRotation(to: videoOutput)
        session.startRunning()
        guard session.isRunning else { throw CameraError.cannotConfigure }
        // Only now is the active format final; photo dimensions must be among the ones it supports.
        var photoSize: CGSize?
        if hasPhoto {
            let largest = CameraSelection.largest(device.activeFormat.supportedMaxPhotoDimensions)
            if let reason = MacSnipCatchException({
                self.photoOutput.maxPhotoQualityPrioritization = .quality
                if let largest { self.photoOutput.maxPhotoDimensions = largest }
            }) { LoggingService.shared.framework("Camera photo configuration rejected", detail: reason) }
            let used = largest ?? CMVideoFormatDescriptionGetDimensions(device.activeFormat.formatDescription)
            photoSize = CGSize(width: Int(used.width), height: Int(used.height))
        }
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
                      let connection = self.photoOutput.connection(with: .video),
                      connection.isActive, connection.isEnabled else { // otherwise the capture call raises
                    return continuation.resume(throwing: CameraError.noImage)
                }
                let delegate = PhotoDelegate(continuation)
                self.photoDelegate = delegate
                if let reason = MacSnipCatchException({
                    self.applyRotation(to: self.photoOutput)
                    self.photoOutput.capturePhoto(with: self.photoSettings(), delegate: delegate)
                }) {
                    LoggingService.shared.framework("Camera photo capture rejected", detail: reason)
                    delegate.finish(.failure(CameraError.noImage)) // the video frame is used instead
                    return
                }
                // Some devices never answer: give up, so that the video frame can be used instead.
                Task {
                    try? await Task.sleep(for: Self.photoTimeout)
                    delegate.finish(.failure(CameraError.noImage))
                }
            }
        }
    }

    /// Asks only for what the output currently allows; anything beyond that raises an exception.
    private func photoSettings() -> AVCapturePhotoSettings {
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = photoOutput.maxPhotoQualityPrioritization
        let wanted = photoOutput.maxPhotoDimensions
        let supported = (session.inputs.first as? AVCaptureDeviceInput)?
            .device.activeFormat.supportedMaxPhotoDimensions ?? []
        if supported.contains(where: { $0.width == wanted.width && $0.height == wanted.height }) {
            settings.maxPhotoDimensions = wanted
        }
        return settings
    }

    func latestFrame() async -> CGImage? {
        let buffer = freshFrame()
        guard let buffer else { return nil }
        let image = CIImage(cvPixelBuffer: buffer)
        return CIContext().createCGImage(image, from: image.extent)
    }

    private func freshFrame() -> CVPixelBuffer? {
        lock.withLock { ContinuousClock.now - frameTime <= Self.maximumFrameAge ? frame : nil }
    }

    func isDelivering() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                let device = (self.session.inputs.first as? AVCaptureDeviceInput)?.device
                continuation.resume(returning: self.session.isRunning && device?.isConnected == true
                    && device?.isSuspended == false && self.freshFrame() != nil)
            }
        }
    }

    func stop() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                self.suspensionObservation?.invalidate()
                self.suspensionObservation = nil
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
        lock.withLock {
            frame = buffer
            frameTime = .now
        }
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
