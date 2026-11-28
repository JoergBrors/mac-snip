import Foundation

/// Where the countdown window appears (AppKit coordinates). Pure, so it can be unit tested.
enum CountdownPlacement {
    static let margin: CGFloat = 24

    /// The position the user chose is kept while it is on a screen and does not cover the capture area.
    /// Otherwise: top centre of the capture area's screen, then other places that leave the area free.
    static func origin(size: CGSize, screens: [CGRect], avoiding area: CGRect?, preferred: CGPoint?) -> CGPoint {
        func free(_ origin: CGPoint) -> Bool {
            let frame = CGRect(origin: origin, size: size)
            return screens.contains { $0.contains(frame) } && !(area.map { frame.intersects($0) } ?? false)
        }
        if let preferred, free(preferred) { return preferred }
        guard let first = screens.first else { return .zero }
        let home = area.flatMap { a in
            screens.max { overlap($0, a) < overlap($1, a) }
        } ?? first
        // The home screen first, then the others.
        for screen in [home] + screens.filter({ $0 != home }) {
            let left = screen.minX + margin, right = screen.maxX - size.width - margin
            let centre = screen.midX - size.width / 2
            let top = screen.maxY - size.height - margin, bottom = screen.minY + margin
            var candidates = [CGPoint(x: centre, y: top), CGPoint(x: centre, y: bottom),
                              CGPoint(x: right, y: top), CGPoint(x: left, y: top),
                              CGPoint(x: right, y: bottom), CGPoint(x: left, y: bottom)]
            if let area { // directly next to the area, kept within the screen
                let x = min(max(area.midX - size.width / 2, screen.minX), screen.maxX - size.width)
                let y = min(max(area.midY - size.height / 2, screen.minY), screen.maxY - size.height)
                candidates += [CGPoint(x: x, y: area.maxY + 8), CGPoint(x: x, y: area.minY - size.height - 8),
                               CGPoint(x: area.maxX + 8, y: y), CGPoint(x: area.minX - size.width - 8, y: y)]
            }
            if let spot = candidates.first(where: free) { return spot }
        }
        // The area fills every screen: show it at the top, where it can be dragged away. It is never captured.
        return CGPoint(x: home.midX - size.width / 2, y: home.maxY - size.height - margin)
    }

    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let i = a.intersection(b)
        return i.isNull ? 0 : i.width * i.height
    }
}
