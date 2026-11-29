import Foundation

struct ProcessResult: Sendable {
    var status: Int32
    var output: String
    var errorOutput: String
}

/// Runs an external program with an argument list; no shell is involved.
protocol ProcessRunning: Sendable {
    func run(_ executable: URL, arguments: [String], environment: [String: String], timeout: Duration,
             onError: @escaping @Sendable (String) -> Void) async throws -> ProcessResult
}

struct ProcessRunner: ProcessRunning {
    static let maximumOutput = 1_000_000

    private final class Collector: @unchecked Sendable {
        private let lock = NSLock()
        private var data = Data()
        func append(_ chunk: Data) { lock.withLock { if data.count < ProcessRunner.maximumOutput { data.append(chunk) } } }
        var text: String { lock.withLock { String(decoding: data, as: UTF8.self) } }
    }

    private final class Handle: @unchecked Sendable {
        let process = Process()
        private let lock = NSLock()
        private(set) var timedOut = false
        /// SIGINT lets the program cancel the device operation cleanly; it is killed if it does not stop.
        func stop(timeout: Bool = false) {
            lock.withLock { if timeout { timedOut = true } }
            guard process.isRunning else { return }
            process.interrupt()
            DispatchQueue.global().asyncAfter(deadline: .now() + 8) { [self] in
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
        }
    }

    func run(_ executable: URL, arguments: [String], environment: [String: String], timeout: Duration,
             onError: @escaping @Sendable (String) -> Void) async throws -> ProcessResult {
        let handle = Handle()
        let process = handle.process
        process.executableURL = executable
        process.arguments = arguments
        process.environment = environment
        let out = Pipe(), err = Pipe(), output = Collector(), errors = Collector()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice
        // Both pipes and the exit are awaited. `waitUntilExit()` is not used: on a background queue it can miss the
        // exit and wait forever.
        let group = DispatchGroup()
        group.enter()
        process.terminationHandler = { _ in group.leave() }
        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            do { try process.run() } catch {
                group.leave()
                throw error
            }
            let timer = Task {
                try await Task.sleep(for: timeout)
                handle.stop(timeout: true)
            }
            defer { timer.cancel() }
            return try await withCheckedThrowingContinuation { continuation in
                for (pipe, collector, isError) in [(out, output, false), (err, errors, true)] {
                    DispatchQueue.global().async(group: group) {
                        while true {
                            let chunk = pipe.fileHandleForReading.availableData
                            if chunk.isEmpty { break }
                            collector.append(chunk)
                            if isError { onError(String(decoding: chunk, as: UTF8.self)) }
                        }
                    }
                }
                group.notify(queue: .global()) {
                    if handle.timedOut { return continuation.resume(throwing: ScannerError.timedOut) }
                    continuation.resume(returning: ProcessResult(
                        status: handle.process.terminationStatus, output: output.text, errorOutput: errors.text))
                }
            }
        } onCancel: { handle.stop() }
    }
}
