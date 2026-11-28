import XCTest
@testable import MacSnip

final class PongTests: XCTestCase {
    private func running(ball: CGPoint, velocity: CGVector) -> PongGame {
        var game = PongGame()
        game.ball = ball
        game.velocity = velocity
        game.isRunning = true
        return game
    }

    func testNothingMovesUntilStarted() {
        var game = PongGame()
        game.step(0.02)
        XCTAssertEqual(game, PongGame())
        game.toggle(angle: 0)
        game.step(0.02, serveAngle: 0)
        XCTAssertGreaterThan(game.ball.x, PongGame.size.width / 2)
    }

    func testWallBounce() {
        var game = running(ball: CGPoint(x: 300, y: 9), velocity: CGVector(dx: 100, dy: -300))
        game.step(0.03)
        XCTAssertGreaterThan(game.velocity.dy, 0)
        XCTAssertGreaterThanOrEqual(game.ball.y, PongGame.ballRadius)
    }

    func testPaddleReturnsBallFaster() {
        var game = running(ball: CGPoint(x: 40, y: 180), velocity: CGVector(dx: -300, dy: 0))
        game.step(0.03)
        XCTAssertGreaterThan(game.velocity.dx, 300)
        XCTAssertEqual(game.playerScore + game.computerScore, 0)
    }

    func testLongPauseDoesNotTunnelThroughPaddle() {
        var game = running(ball: CGPoint(x: 45, y: 180), velocity: CGVector(dx: -600, dy: 0))
        game.step(5)
        XCTAssertGreaterThan(game.velocity.dx, 0)
    }

    func testMissScoresAndMatchEnds() {
        var game = running(ball: CGPoint(x: 2, y: 20), velocity: CGVector(dx: -600, dy: 0))
        game.playerY = 300
        game.computerScore = PongGame.winningScore - 1
        game.step(0.03, serveAngle: 0)
        XCTAssertEqual(game.winnerIsPlayer, false)
        XCTAssertFalse(game.isRunning)
        game.toggle(angle: 0)
        XCTAssertEqual(game.computerScore, 0)
        XCTAssertTrue(game.isRunning)
    }

    func testPaddlesStayInsideAndComputerSpeedIsLimited() {
        var game = running(ball: CGPoint(x: 400, y: 350), velocity: CGVector(dx: 100, dy: 0))
        game.movePlayer(to: -100)
        XCTAssertEqual(game.playerY, PongGame.paddle.height / 2)
        let before = game.computerY
        game.step(0.02)
        XCTAssertEqual(game.computerY - before, PongGame.computerSpeed * 0.02, accuracy: 0.001)
    }

    /// A casual player: sees the ball a quarter second late, moves slowly and not exactly to it.
    func testCasualPlayerWinsComfortably() {
        let frame: CGFloat = 1.0 / 60
        var totalPlayer = 0, totalComputer = 0
        for match in 0..<20 {
            var game = PongGame()
            var seen: [CGFloat] = []
            var serve = match
            func angle() -> CGFloat { serve += 3; return CGFloat(serve % 11 - 5) / 10 }
            game.toggle(angle: angle())
            for tick in 0..<60_000 where game.winnerIsPlayer == nil {
                seen.append(game.ball.y)
                let late = seen[max(seen.count - 16, 0)] + CGFloat((tick / 90 + match) % 5 - 2) * 20
                let reach = 220 * frame
                game.movePlayer(to: game.playerY + min(max(late - game.playerY, -reach), reach))
                game.step(frame, serveAngle: angle())
            }
            XCTAssertNotNil(game.winnerIsPlayer, "match \(match) did not end")
            totalPlayer += game.winnerIsPlayer == true ? 1 : 0
            totalComputer += game.winnerIsPlayer == false ? 1 : 0
        }
        print("PONG casual player won \(totalPlayer) of 20 matches, computer \(totalComputer)")
        XCTAssertGreaterThanOrEqual(totalPlayer, 15)
    }

    func testAboutTextContainsVersionAndBuildInBothLanguages() {
        let info = AppInfo()
        for language in ["de", "en"] {
            let text = L10n.t("about.version", in: language, info.version, info.build)
            XCTAssertTrue(text.contains(info.version) && text.contains(info.build), text)
        }
    }

    func testAboutShowsBundleVersion() {
        let info = AppInfo()
        XCTAssertEqual(info.version, Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        XCTAssertNotEqual(info.build, "?")
        XCTAssertEqual(AppInfo.author, "Jörg Brors")
    }
}
