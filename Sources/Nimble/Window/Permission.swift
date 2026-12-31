import AppKit
import AVFoundation

enum Permission: CaseIterable {
    case microphone, control, pictures

    var title: String {
        switch self { case .microphone: "Microphone"; case .control: "Accessibility"; case .pictures: "Screen Recording" }
    }
    var detail: String {
        switch self {
        case .microphone: "To hear you."
        case .control: "To click and type for you."
        case .pictures: "To see games and images."
        }
    }
    /// Said in the person's words before the Mac asks.
    var promise: String {
        switch self {
        case .microphone: "Let Nimble hear you"
        case .control: "Let Nimble click and type for you"
        case .pictures: "Let Nimble see the window in front"
        }
    }
    var reason: String {
        switch self {
        case .microphone: "Nimble turns your voice into words on this Mac. It only listens after you turn it on."
        case .control: "Your Mac calls this Accessibility. Nimble only uses it when you ask for something."
        case .pictures: "Some things, like games and images, can only be seen. Nimble looks at the window in front, and only while it’s doing something for you."
        }
    }
    @MainActor var isAllowed: Bool {
        switch self {
        case .microphone: AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        case .control: AXIsProcessTrusted()
        case .pictures: WindowCamera.isAllowed
        }
    }
    /// Read live every time, so switching one off later locks Nimble again.
    @MainActor static var firstMissing: Permission? { allCases.first { !$0.isAllowed } }

    /// macOS only tells an app about Screen Recording after it has been reopened.
    @MainActor static func reopenNimble() {
        let setup = NSWorkspace.OpenConfiguration()
        setup.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: setup) { _, error in
            guard error == nil else { return }
            DispatchQueue.main.async { NSApplication.shared.terminate(nil) }
        }
    }

    /// After an update macOS keeps the old copy's switch. It looks on but does nothing, so remove it before asking.
    /// Once each time Nimble opens: Screen Recording only counts after reopening, and clearing it again would undo it.
    @MainActor private func forgetOldCopy() async {
        guard let service = settingsName, !isAllowed, !Self.cleared.contains(self), let id = Bundle.main.bundleIdentifier else { return }
        Self.cleared = Self.cleared.union([self])
        let tool = Process()
        tool.executableURL = URL(filePath: "/usr/bin/tccutil")
        tool.arguments = ["reset", service, id] // Only Nimble's own entry.
        tool.standardOutput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        let status: Int32? = await withCheckedContinuation { done in
            tool.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do { try tool.run() } catch {
                tool.terminationHandler = nil
                done.resume(returning: nil)
            }
        }
        if status != 0 { NSLog("Nimble: the old %@ switch couldn't be cleared", service) }
    }
    @MainActor private static var cleared: Set<Permission> = []
    private var settingsName: String? {
        switch self { case .microphone: nil; case .control: "Accessibility"; case .pictures: "ScreenCapture" }
    }

    @MainActor func ask() async {
        await forgetOldCopy()
        switch self {
        case .microphone:
            if AVCaptureDevice.authorizationStatus(for: .audio) == .denied { open("Privacy_Microphone") } else { _ = await VoiceListener.requestAccess() }
        case .control: AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        case .pictures: if !CGRequestScreenCaptureAccess() { open("Privacy_ScreenCapture") }
        }
    }
    @MainActor private func open(_ pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") { NSWorkspace.shared.open(url) }
    }
}
