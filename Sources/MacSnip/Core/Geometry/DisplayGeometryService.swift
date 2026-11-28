import AppKit
import CoreGraphics

@MainActor
protocol DisplayGeometryServicing: AnyObject {
    func displays() -> [DisplayInfo]
    /// Height of the primary screen, the pivot of AppKit<->Quartz conversion.
    var primaryHeight: CGFloat { get }
    /// Display under the mouse pointer.
    func displayUnderMouse() -> DisplayInfo?
    /// Stable string describing the current layout; changes when displays are added/removed/moved/rescaled.
    func configurationSignature() -> String
}

@MainActor
final class DisplayGeometryService: DisplayGeometryServicing {
    func displays() -> [DisplayInfo] {
        NSScreen.screens.compactMap { screen in
            guard let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { return nil }
            let id = CGDirectDisplayID(num.uint32Value)
            return DisplayInfo(id: id, frame: CGDisplayBounds(id), scale: screen.backingScaleFactor)
        }
    }

    var primaryHeight: CGFloat {
        // The primary screen is the one whose AppKit frame origin is (0,0); NSScreen.screens[0] by contract.
        NSScreen.screens.first?.frame.height ?? CGDisplayBounds(CGMainDisplayID()).height
    }

    func displayUnderMouse() -> DisplayInfo? {
        let p = CoordinateConverter.appKitToQuartz(NSEvent.mouseLocation, primaryHeight: primaryHeight)
        return CoordinateConverter.display(containing: p, in: displays())
    }

    func configurationSignature() -> String {
        displays().sorted { $0.id < $1.id }
            .map { "\($0.id):\($0.frame.debugDescription)@\($0.scale)" }
            .joined(separator: "|")
    }
}
