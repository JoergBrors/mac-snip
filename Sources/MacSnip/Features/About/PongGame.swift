import CoreGraphics
import Foundation

/// Pure game logic of the easter egg (no UI, no timers). Coordinates: origin top left, field `size`.
struct PongGame: Equatable {
    static let size = CGSize(width: 600, height: 360)
    /// An easter egg should be fun, not hard: the player's paddle is much taller than the computer's.
    static let paddle = CGSize(width: 10, height: 120)
    static let computerPaddle = CGSize(width: 10, height: 60)
    static let ballRadius: CGFloat = 7
    static let inset: CGFloat = 20
    static let winningScore = 5
    static let playerSpeed: CGFloat = 380
    /// Deliberately sluggish, and it only starts to move once the ball has crossed the middle.
    static let computerSpeed: CGFloat = 120
    static let serveSpeed: CGFloat = 190
    static let maximumSpeed: CGFloat = 330
    static let speedUp: CGFloat = 1.03

    /// Paddle centres.
    var playerY = size.height / 2
    var computerY = size.height / 2
    var ball = CGPoint(x: size.width / 2, y: size.height / 2)
    var velocity = CGVector.zero
    var playerScore = 0
    var computerScore = 0
    var isRunning = false

    var winnerIsPlayer: Bool? {
        if playerScore >= Self.winningScore { return true }
        if computerScore >= Self.winningScore { return false }
        return nil
    }

    /// Starts, pauses or - after a finished match - restarts.
    mutating func toggle(angle: CGFloat = .random(in: -0.5...0.5)) {
        if winnerIsPlayer != nil { self = PongGame() }
        if velocity == .zero { serve(towardsPlayer: false, angle: angle) }
        isRunning.toggle()
    }

    mutating func movePlayer(to y: CGFloat) { playerY = Self.clampPaddle(y, height: Self.paddle.height) }

    private mutating func serve(towardsPlayer: Bool, angle: CGFloat) {
        ball = CGPoint(x: Self.size.width / 2, y: Self.size.height / 2)
        velocity = CGVector(dx: (towardsPlayer ? -1 : 1) * Self.serveSpeed * cos(angle),
                            dy: Self.serveSpeed * sin(angle))
    }

    /// Advances the match. `direction` is -1 (up), 0 or 1 (down) from the keyboard.
    mutating func step(_ elapsed: CGFloat, direction: CGFloat = 0, serveAngle: CGFloat = .random(in: -0.5...0.5)) {
        guard isRunning else { return }
        // Large gaps (window dragged, machine asleep) must not let the ball tunnel through a paddle.
        let dt = min(max(elapsed, 0), 1.0 / 30)
        movePlayer(to: playerY + direction * Self.playerSpeed * dt)
        let target = velocity.dx > 0 && ball.x > Self.size.width / 2 ? ball.y : Self.size.height / 2
        let reach = Self.computerSpeed * dt
        computerY = Self.clampPaddle(computerY + min(max(target - computerY, -reach), reach),
                                     height: Self.computerPaddle.height)

        let previousX = ball.x
        ball.x += velocity.dx * dt
        ball.y += velocity.dy * dt
        let r = Self.ballRadius
        if ball.y < r { ball.y = 2 * r - ball.y; velocity.dy = abs(velocity.dy) }
        if ball.y > Self.size.height - r { ball.y = 2 * (Self.size.height - r) - ball.y; velocity.dy = -abs(velocity.dy) }

        let playerFace = Self.inset + Self.paddle.width + r
        let computerFace = Self.size.width - Self.inset - Self.paddle.width - r
        if velocity.dx < 0, previousX >= playerFace, ball.x < playerFace, hits(playerY, height: Self.paddle.height) {
            bounce(from: playerY, height: Self.paddle.height, at: playerFace, direction: 1)
        } else if velocity.dx > 0, previousX <= computerFace, ball.x > computerFace,
                  hits(computerY, height: Self.computerPaddle.height) {
            bounce(from: computerY, height: Self.computerPaddle.height, at: computerFace, direction: -1)
        }

        if ball.x < -r { computerScore += 1; point(towardsPlayer: false, angle: serveAngle) }
        if ball.x > Self.size.width + r { playerScore += 1; point(towardsPlayer: true, angle: serveAngle) }
    }

    private func hits(_ paddleY: CGFloat, height: CGFloat) -> Bool {
        abs(ball.y - paddleY) <= height / 2 + Self.ballRadius
    }

    /// The further from the paddle centre, the steeper the return; every hit is a little faster.
    private mutating func bounce(from paddleY: CGFloat, height: CGFloat, at x: CGFloat, direction: CGFloat) {
        let offset = min(max((ball.y - paddleY) / (height / 2), -1), 1)
        let speed = min(hypot(velocity.dx, velocity.dy) * Self.speedUp, Self.maximumSpeed)
        let angle = offset * .pi / 4.5
        velocity = CGVector(dx: direction * speed * cos(angle), dy: speed * sin(angle))
        ball.x = x
    }

    private mutating func point(towardsPlayer: Bool, angle: CGFloat) {
        serve(towardsPlayer: towardsPlayer, angle: angle)
        if winnerIsPlayer != nil { isRunning = false }
    }

    static func clampPaddle(_ y: CGFloat, height: CGFloat) -> CGFloat {
        min(max(y, paddle.height / 2), size.height - paddle.height / 2)
    }
}
