import SwiftUI

/// Easter egg. The animation runs only while a match is in progress.
struct PongView: View {
    let back: () -> Void
    @State private var game = PongGame()
    @State private var keys: Set<KeyEquivalent> = []
    @State private var lastFrame: Date?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Text(L10n.t("pong.you", game.playerScore)).monospacedDigit()
                Spacer()
                Text("PONG").font(.system(.title2, design: .monospaced).bold())
                Spacer()
                Text(L10n.t("pong.computer", game.computerScore)).monospacedDigit()
            }
            TimelineView(.animation(paused: !game.isRunning)) { timeline in
                field.onChange(of: timeline.date) { _, date in advance(to: date) }
            }
            .frame(width: PongGame.size.width, height: PongGame.size.height)
            .onContinuousHover { phase in
                if case .active(let point) = phase { game.movePlayer(to: point.y) }
            }
            .onTapGesture { toggle() }
            Text(L10n.t("pong.help", PongGame.winningScore)).font(.caption).foregroundStyle(.secondary)
            Button(L10n.t("pong.back"), action: back).keyboardShortcut(.cancelAction)
        }
        .frame(width: PongGame.size.width)
        .padding(16)
        .fixedSize() // the window takes exactly this size
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { focused = true }
        .onKeyPress(phases: [.down, .up]) { press in
            let moving: [KeyEquivalent] = [.upArrow, .downArrow, "w", "s"]
            if press.key == .space {
                if press.phase == .down { toggle() }
                return .handled
            }
            guard moving.contains(press.key) else { return .ignored }
            if press.phase == .down { keys.insert(press.key) } else { keys.remove(press.key) }
            return .handled
        }
    }

    private var field: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black))
            var net = Path()
            net.move(to: CGPoint(x: size.width / 2, y: 0))
            net.addLine(to: CGPoint(x: size.width / 2, y: size.height))
            context.stroke(net, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 2, dash: [8, 10]))
            for (x, y, paddle) in [
                (PongGame.inset, game.playerY, PongGame.paddle),
                (size.width - PongGame.inset - PongGame.computerPaddle.width, game.computerY, PongGame.computerPaddle),
            ] {
                context.fill(Path(CGRect(x: x, y: y - paddle.height / 2, width: paddle.width, height: paddle.height)),
                             with: .color(.white))
            }
            let r = PongGame.ballRadius
            context.fill(Path(ellipseIn: CGRect(x: game.ball.x - r, y: game.ball.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(.accentColor))
            if !game.isRunning {
                let key = game.winnerIsPlayer.map { $0 ? "pong.won" : "pong.lost" } ?? "pong.start"
                context.draw(Text(L10n.t(key)).font(.headline).foregroundStyle(.white),
                             at: CGPoint(x: size.width / 2, y: size.height * 0.25))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel("Pong")
    }

    private func toggle() {
        lastFrame = nil
        game.toggle()
        focused = true
    }

    private func advance(to date: Date) {
        defer { lastFrame = date }
        guard let lastFrame else { return }
        let up = keys.contains(.upArrow) || keys.contains("w")
        let down = keys.contains(.downArrow) || keys.contains("s")
        game.step(CGFloat(date.timeIntervalSince(lastFrame)), direction: (down ? 1 : 0) - (up ? 1 : 0))
    }
}
