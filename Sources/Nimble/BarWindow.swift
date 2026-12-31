import AppKit
import SwiftUI

/// Can take typing without pulling the app you're controlling out of the front.
final class FloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    /// macOS normally pushes windows below the menu bar, but the notch is up there.
    override func constrainFrameRect(_ frame: NSRect, to screen: NSScreen?) -> NSRect { frame }
}

/// Holds the bar, either in the notch or floating near the bottom.
@MainActor
final class BarWindow {
    private let panel: FloatingPanel
    private let makeView: (Notch?, PointerWatch, @escaping (CGSize) -> Void, @escaping () -> Void) -> PanelView
    private var notch: Notch?
    private let pointer = PointerWatch()
    /// Room for the tallest question and its shadow. The window keeps this size, because resizing it is what makes motion jerky.
    private static let canvas = CGSize(width: 480, height: 320)
    private var screenChanges: Task<Void, Never>?
    private static let bottomGap = 28.0
    private static let start = NSRect(x: 0, y: 0, width: 300, height: 38)

    var isVisible: Bool { panel.isVisible }

    init(makeView: @escaping (Notch?, PointerWatch, @escaping (CGSize) -> Void, @escaping () -> Void) -> PanelView) {
        self.makeView = makeView
        panel = FloatingPanel(contentRect: Self.start, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "Nimble bar"
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        place()
        // Closing the lid or plugging in a monitor can take the notch away.
        screenChanges = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didChangeScreenParametersNotification).map({ _ in () }) {
                self?.screensChanged()
            }
        }
    }

    func show() { panel.orderFrontRegardless() }
    func hide() { panel.orderOut(nil) }

    private func screensChanged() { if wantedNotch != notch { place() } }

    private var wantedNotch: Notch? { Preferences.shared.usesNotch ? Notch.current : nil }

    /// Draws the bar again wherever it belongs now.
    func place() {
        notch = wantedNotch
        panel.level = notch == nil ? .floating : .statusBar // Above the menu bar.
        panel.hasShadow = notch == nil
        panel.isMovableByWindowBackground = notch == nil
        panel.collectionBehavior = notch == nil ? [.canJoinAllSpaces, .fullScreenAuxiliary] : [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        let host = NSHostingView(rootView: makeView(notch, pointer, { [weak self] in self?.fit($0) }, { [weak self] in self?.panel.makeKeyAndOrderFront(nil) }))
        host.sizingOptions = []
        if notch != nil { host.safeAreaRegions = [] }
        panel.contentView = host
        if let notch {
            panel.setFrame(NSRect(x: notch.top.x - Self.canvas.width / 2, y: notch.top.y - Self.canvas.height,
                                  width: Self.canvas.width, height: Self.canvas.height), display: true)
            pointer.start(panel)
            fit(notch.size)
            return
        }
        pointer.stop()
        if let area = NSScreen.main?.visibleFrame {
            panel.setFrame(Self.start.offsetBy(dx: area.midX - Self.start.width / 2, dy: area.minY + Self.bottomGap), display: true)
        }
    }

    /// In the notch only the clickable part changes. At the bottom the window grows up, so the bar itself stays put.
    private func fit(_ size: CGSize) {
        if let notch { return pointer.use(NSRect(x: notch.top.x - size.width / 2, y: notch.top.y - size.height, width: size.width, height: size.height)) }
        panel.setFrame(NSRect(x: panel.frame.midX - size.width / 2, y: panel.frame.minY, width: size.width, height: size.height), display: true)
        panel.invalidateShadow()
    }
}
