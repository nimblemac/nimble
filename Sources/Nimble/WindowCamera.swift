import AppKit
import ScreenCaptureKit

/// Takes a picture of the front window only, for things with no readable buttons.
enum WindowCamera {
    struct Picture { let jpeg: Data; let frame: CGRect }
    private static let maxWidth = 1200.0

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    static func capture(_ app: NSRunningApplication) async throws -> Picture {
        guard await Preferences.shared.allowsPictures else {
            throw ActionError(message: "Pictures are turned off in Nimble's settings, so work without them.")
        }
        guard isAllowed else {
            CGRequestScreenCaptureAccess()
            throw ActionError(message: "To see pictures and games, turn on Nimble under Privacy & Security > Screen Recording.")
        }
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        let front = ScreenReader.window(of: app).flatMap(ScreenReader.frame)
        let windows = content.windows.filter { $0.owningApplication?.processID == app.processIdentifier && $0.windowLayer == 0 }
        guard let window = windows.first(where: { $0.frame == front }) ?? windows.max(by: { $0.frame.width < $1.frame.width })
        else { throw ActionError(message: "There's no window to look at.") }
        let scale = min(1, maxWidth / window.frame.width)
        let config = SCStreamConfiguration()
        config.width = Int(window.frame.width * scale)
        config.height = Int(window.frame.height * scale)
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: SCContentFilter(desktopIndependentWindow: window), configuration: config)
        guard let jpeg = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.7])
        else { throw ActionError(message: "I couldn't take a picture of the window.") }
        return Picture(jpeg: jpeg, frame: window.frame)
    }
}
