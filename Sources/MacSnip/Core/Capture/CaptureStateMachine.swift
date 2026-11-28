import Foundation

enum CaptureState: String, Equatable, Sendable {
    case idle, selectingRegion, selectingWindow, countingDown
    case capturing, processing, exporting
    case completed, cancelled, failed

    /// True while an operation is in flight (blocks starting another one).
    var isBusy: Bool {
        switch self {
        case .idle, .completed, .cancelled, .failed: false
        default: true
        }
    }
    var isTerminal: Bool { self == .completed || self == .cancelled || self == .failed }
}

struct InvalidTransition: Error, Equatable {
    let from: CaptureState
    let to: CaptureState
}

struct CaptureStateMachine: Sendable {
    private(set) var state: CaptureState = .idle

    static func canTransition(from: CaptureState, to: CaptureState) -> Bool {
        switch from {
        case .idle: [.selectingRegion, .selectingWindow, .countingDown, .capturing, .failed].contains(to)
        case .selectingRegion, .selectingWindow: [.countingDown, .capturing, .cancelled, .failed].contains(to)
        case .countingDown: [.selectingRegion, .selectingWindow, .capturing, .cancelled, .failed].contains(to)
        case .capturing: [.processing, .cancelled, .failed].contains(to)
        case .processing: [.exporting, .cancelled, .failed].contains(to)
        case .exporting: [.completed, .cancelled, .failed].contains(to)
        case .completed, .cancelled, .failed: to == .idle
        }
    }

    mutating func transition(to new: CaptureState) throws {
        guard Self.canTransition(from: state, to: new) else {
            throw InvalidTransition(from: state, to: new)
        }
        state = new
    }

    /// Unconditional cleanup used when an operation ends; always lands in `.idle`.
    mutating func reset() { state = .idle }
}
