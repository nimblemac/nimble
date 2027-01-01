#if NIMBLE_TOOLS
import AppKit
import SwiftUI

/// Plays the notch bar's motion with pretend messages.
@MainActor
enum NotchMotion {
    private struct Demo: View {
        let notch: CGSize
        @State private var state: BarState
        init(notch: CGSize) {
            self.notch = notch
            _state = State(initialValue: BarState(notch: notch, isOpen: false))
        }
        var body: some View {
            BarView(state: state, actions: BarActions()).task {
                let steps = [BarState(mode: .listening, status: "Listening", heard: "Find a hotel in Rome", level: 0.06, notch: notch),
                             BarState(mode: .confirming, status: "Yes, no, or a change?", question: "Click “Reserve”?", facts: "9 to 11 March, 280 euros", notch: notch),
                             BarState(mode: .listening, level: 0.05, notch: notch, isOpen: false)]
                for step in steps + steps {
                    try? await Task.sleep(for: .milliseconds(1100))
                    state = step
                }
            }
        }
    }

    static func run() {
        guard let notch = Notch.current else { return print("no notch") }
        NSApplication.shared.setActivationPolicy(.accessory)
        let size = CGSize(width: 480, height: 320)
        let panel = FloatingPanel(contentRect: NSRect(x: notch.top.x - size.width / 2, y: notch.top.y - size.height, width: size.width, height: size.height),
                                  styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .screenSaver
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        let host = NSHostingView(rootView: Demo(notch: notch.size))
        host.sizingOptions = []
        host.safeAreaRegions = []
        panel.contentView = host
        panel.orderFrontRegardless()
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { exit(0) }
        NSApplication.shared.run()
    }
}
#endif
