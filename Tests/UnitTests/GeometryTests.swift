import XCTest
@testable import MacSnip

final class GeometryTests: XCTestCase {
    // Layout: Retina primary, 1x display to the left (negative x), 1x display above (negative y).
    let left = DisplayInfo(id: 2, frame: CGRect(x: -1920, y: 0, width: 1920, height: 1080), scale: 1)
    let above = DisplayInfo(id: 3, frame: CGRect(x: 0, y: -1080, width: 1920, height: 1080), scale: 1)

    func testAppKitQuartzFlipIsReversible() {
        let r = CGRect(x: -100, y: 950, width: 40, height: 30)
        let q = CoordinateConverter.appKitToQuartz(r, primaryHeight: 900)
        XCTAssertEqual(q, CGRect(x: -100, y: -80, width: 40, height: 30))
        XCTAssertEqual(CoordinateConverter.quartzToAppKit(q, primaryHeight: 900), r)
        XCTAssertEqual(CoordinateConverter.appKitToQuartz(CGPoint(x: 5, y: 0), primaryHeight: 900), CGPoint(x: 5, y: 900))
    }

    func testRetinaScaling() throws {
        let plan = try CompositionPlanner.plan(selection: CGRect(x: 10, y: 20, width: 100, height: 50),
                                               displays: [primaryDisplay])
        XCTAssertEqual(plan.canvasWidth, 200)
        XCTAssertEqual(plan.canvasHeight, 100)
        XCTAssertEqual(plan.segments[0].sourceRect, CGRect(x: 10, y: 20, width: 100, height: 50))
    }

    func testPixelAlignmentExpandsOutward() {
        let r = CoordinateConverter.pixelAligned(CGRect(x: 0.3, y: 0.7, width: 10, height: 10), scale: 2)
        XCTAssertEqual(r, CGRect(x: 0, y: 0.5, width: 10.5, height: 10.5))
    }

    func testNegativeCoordinatesProduceDisplayLocalSource() throws {
        let plan = try CompositionPlanner.plan(selection: CGRect(x: -1900, y: 10, width: 100, height: 100),
                                               displays: [primaryDisplay, left])
        XCTAssertEqual(plan.segments.count, 1)
        XCTAssertEqual(plan.segments[0].display.id, 2)
        XCTAssertEqual(plan.segments[0].sourceRect.origin, CGPoint(x: 20, y: 10))
        XCTAssertEqual(plan.canvasWidth, 100)
    }

    func testMixedScalingAcrossDisplaysUsesHighestScale() throws {
        let plan = try CompositionPlanner.plan(selection: CGRect(x: -50, y: 0, width: 100, height: 10),
                                               displays: [primaryDisplay, left])
        XCTAssertEqual(plan.outputScale, 2)
        XCTAssertEqual(plan.canvasWidth, 200)
        let l = try XCTUnwrap(plan.segments.first { $0.display.id == 2 })
        let p = try XCTUnwrap(plan.segments.first { $0.display.id == 1 })
        XCTAssertEqual(l.pixelWidth, 50)   // native 1x
        XCTAssertEqual(p.pixelWidth, 100)  // native 2x
        XCTAssertEqual(l.destination, CGRect(x: 0, y: 0, width: 100, height: 20))
        XCTAssertEqual(p.destination, CGRect(x: 100, y: 0, width: 100, height: 20))
    }

    func testVerticalArrangement() throws {
        let plan = try CompositionPlanner.plan(selection: CGRect(x: 0, y: -10, width: 10, height: 20),
                                               displays: [primaryDisplay, above])
        let a = try XCTUnwrap(plan.segments.first { $0.display.id == 3 })
        XCTAssertEqual(a.sourceRect.origin.y, 1070)
        XCTAssertEqual(a.destination.minY, 0)
        XCTAssertEqual(plan.segments.first { $0.display.id == 1 }?.destination.minY, 20)
    }

    func testInvalidSelections() {
        for rect in [CGRect.zero, CGRect(x: 0, y: 0, width: 0.5, height: 10),
                     CGRect(x: CGFloat.nan, y: 0, width: 10, height: 10)] {
            XCTAssertThrowsError(try CompositionPlanner.plan(selection: rect, displays: [primaryDisplay])) {
                XCTAssertEqual($0 as? CaptureError, .invalidSelection)
            }
        }
        XCTAssertThrowsError(try CompositionPlanner.plan(
            selection: CGRect(x: 9000, y: 0, width: 10, height: 10), displays: [primaryDisplay])) {
            XCTAssertEqual($0 as? CaptureError, .selectionOutsideDisplays)
        }
    }

    func testNearestDisplayFallback() {
        XCTAssertEqual(CoordinateConverter.display(containing: CGPoint(x: -3000, y: 5),
                                                   in: [primaryDisplay, left])?.id, 2)
    }

    func testLastRegionValidation() throws {
        let record = LastCaptureRecord(mode: .region, rect: CGRect(x: -100, y: 0, width: 50, height: 50), displayID: 2)
        XCTAssertEqual(try CompositionPlanner.validateLastRegion(record, displays: [primaryDisplay, left]), record.rect)
        XCTAssertThrowsError(try CompositionPlanner.validateLastRegion(record, displays: [primaryDisplay]))
    }

    func testComposerPlacesSegmentsTopLeftOrigin() throws {
        let plan = try CompositionPlanner.plan(selection: CGRect(x: 0, y: -10, width: 10, height: 20),
                                               displays: [primaryDisplay, above])
        let parts = plan.segments.map {
            (segment: $0, image: makeImage(width: $0.pixelWidth, height: $0.pixelHeight, gray: $0.display.id == 3 ? 1 : 0))
        }
        let out = try ImageComposer.compose(parts: parts, plan: plan)
        XCTAssertEqual(out.width, 20)
        XCTAssertEqual(out.height, 40)
        let rep = NSBitmapImageRep(cgImage: out)
        XCTAssertGreaterThan(rep.colorAt(x: 5, y: 2)!.redComponent, 0.9)  // upper display on top
        XCTAssertLessThan(rep.colorAt(x: 5, y: 37)!.redComponent, 0.1)
    }

    func testCaptureFrameSitsOutsideButStaysOnDesktop() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        XCTAssertEqual(CaptureFrameGeometry.frameRect(around: CGRect(x: 100, y: 100, width: 50, height: 40),
                                                      screens: [screen]),
                       CGRect(x: 98.5, y: 98.5, width: 53, height: 43))
        XCTAssertEqual(CaptureFrameGeometry.frameRect(around: screen, screens: [screen]),
                       screen.insetBy(dx: 1.5, dy: 1.5))
    }

    @MainActor func testDragInEveryDirectionNormalizes() {
        let a = NSPoint(x: 10, y: 10)
        for b in [NSPoint(x: 0, y: 0), NSPoint(x: 20, y: 0), NSPoint(x: 0, y: 20), NSPoint(x: 20, y: 20)] {
            let r = RegionSelectionController.rect(from: a, to: b)
            XCTAssertEqual(r.size, NSSize(width: 10, height: 10))
            XCTAssertEqual(r.origin, NSPoint(x: min(a.x, b.x), y: min(a.y, b.y)))
        }
    }
}
