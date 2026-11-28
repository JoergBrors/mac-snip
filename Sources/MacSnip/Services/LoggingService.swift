import Foundation
import os

/// Thin OSLog wrapper. Only static, non-sensitive messages are logged; never screenshot or clipboard contents.
struct LoggingService: Sendable {
    static let shared = LoggingService()
    private let logger = Logger(subsystem: "app.macsnip.MacSnip", category: "app")

    func info(_ message: StaticString) { logger.info("\(message, privacy: .public)") }
    func error(_ message: StaticString) { logger.error("\(message, privacy: .public)") }
    func debug(_ message: StaticString) { logger.debug("\(message, privacy: .public)") }
    /// Logs a message of a system framework about its own configuration; never pass user content.
    func framework(_ message: StaticString, detail: String) {
        logger.error("\(message, privacy: .public): \(detail, privacy: .public)")
    }
    /// Logs an error *type/code* only (no payloads).
    func error(_ message: StaticString, code: Int) {
        logger.error("\(message, privacy: .public) code=\(code, privacy: .public)")
    }
}
