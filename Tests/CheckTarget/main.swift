// Helper process for the live checks: shows one solid-coloured window that MacSnip may capture
// (MacSnip excludes its own windows, so the target must belong to another process).
// Arguments: x y width height (AppKit coordinates). Commands on stdin: "red" | "green" | "quit".
import AppKit

let numbers = CommandLine.arguments.dropFirst().compactMap { Double($0) }
guard numbers.count == 4 else { exit(2) }

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let window = NSWindow(contentRect: NSRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]),
                      styleMask: [.borderless], backing: .buffered, defer: false)
window.level = .floating
window.hasShadow = true
window.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
window.setFrame(NSRect(x: numbers[0], y: numbers[1], width: numbers[2], height: numbers[3]), display: true)
window.orderFrontRegardless()
print("ready \(window.windowNumber)")
fflush(stdout)

Thread.detachNewThread {
    while let line = readLine() {
        if line == "quit" { break }
        DispatchQueue.main.sync {
            MainActor.assumeIsolated {
                window.backgroundColor = NSColor(srgbRed: line == "red" ? 1 : 0, green: line == "green" ? 1 : 0,
                                                 blue: 0, alpha: 1)
                window.display()
            }
        }
    }
    exit(0) // also when the test process goes away
}
app.run()
