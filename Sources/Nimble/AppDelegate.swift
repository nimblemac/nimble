import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var bar: BarWindow?
    private var window: NSWindow?
    private var controller: Controller?
    private var model: AppModel?
    /// macOS can hand over the website's link before everything is ready.
    private var cameFromWebsite = false
    private var menuItem: NSStatusItem?
    private static let busyCheck: Duration = .seconds(2)
    private static let shortcutTries = 10
    private static let shortcutPause: Duration = .milliseconds(300)

    func applicationDidFinishLaunching(_ notification: Notification) {
        let hub = AIHub(), controller = Controller(catalog: .scan(), hub: hub)
        let model = AppModel(hub: hub, account: AccountService())
        self.controller = controller
        self.model = model
        controller.blocker = { model.blocker }
        controller.freeLeft = { model.freeLeft }
        controller.onFreeCommand = model.countFree
        controller.aiWait = { model.aiWait }
        controller.openWindow = { [weak self] in model.moveOn(); self?.openWindow() }
        model.onConnected = controller.aiChanged
        model.onUpdate = { [weak self] in
            Task {
                while [.working, .confirming, .listening].contains(controller.mode) { try? await Task.sleep(for: Self.busyCheck) }
                self?.openWindow()
            }
        }
        controller.onRing = { [weak self] in self?.showBar() }
        model.onFinish = { [weak self] in self?.showBar() }
        model.onReady = { [weak self] in self?.window?.close() }
        controller.onPracticed = { [weak self] in
            self?.window?.orderFrontRegardless()
            NSApplication.shared.activate()
        }
        controller.onQuiet = { [weak self] in
            guard model.isReviewDue else { return }
            model.askForReview()
            self?.openWindow()
        }
        makeBar(controller)
        addMenus()
        if !HotKeys.install(talk: { [weak self] in self?.showBar(); controller.toggleListening() }, stop: controller.stop,
                            shortcut: Preferences.shared.shortcut) {
            keepAskingForShortcut(model)
        }
        model.keepChecking()
        if cameFromWebsite { model.openedFromWebsite(); openWindow() } else if model.page == .settings || isOpenedByMac { showBar() } else { openWindow() }
    }

    /// Only the one address the website's button uses. Nothing in it can choose what is downloaded.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard urls.contains(where: { ["nimble", "nimble-test"].contains($0.scheme) && $0.host() == "ai" }) else { return }
        guard let model else { return cameFromWebsite = true }
        model.openedFromWebsite()
        openWindow()
    }

    func applicationWillTerminate(_ notification: Notification) { LocalAI.stopLeftover() }

    /// Opened at startup, not by the person, so no window gets in their way.
    private var isOpenedByMac: Bool {
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == AEEventID(kAEOpenApplication) && event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    /// Tries for a few seconds, then moves to a spare shortcut and says so. The page that opens is where it can be changed.
    private func keepAskingForShortcut(_ model: AppModel) {
        Task {
            for _ in 0..<Self.shortcutTries {
                try? await Task.sleep(for: Self.shortcutPause)
                if HotKeys.retry(Preferences.shared.shortcut) { return }
            }
            let taken = Preferences.shared.shortcut
            let hasSpare = taken == .usual && Preferences.shared.use(.spare)
            model.tab = .voice
            openWindow()
            if hasSpare {
                model.note = "Another app uses \(taken.name), so press \(Shortcut.spare.name) instead."
            } else { model.problem = "Another app uses \(taken.name). Pick a new shortcut under Voice and shortcuts." }
        }
    }

    private func makeBar(_ controller: Controller) {
        bar = BarWindow { notch, pointer, onResize, onType in
            PanelView(controller: controller, notch: notch, pointer: pointer, onResize: onResize, onType: onType,
                      onSetUp: { [weak self] in self?.model?.moveOn(); self?.model?.tab = .ai; self?.openWindow() })
        }
        Preferences.shared.onBarMoved = { [weak self] in self?.bar?.place() }
    }

    private func showBar() { bar?.show() }

    @objc private func openWindow() {
        guard let model, let controller else { return }
        let window = window ?? makeWindow(MainView(model: model, controller: controller))
        self.window = window
        window.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate()
    }

    private func makeWindow(_ view: MainView) -> NSWindow {
        let window = NSWindow(contentRect: .init(x: 0, y: 0, width: 900, height: 720),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Nimble"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden // The bar inside already says it.
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(Brand.window)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 780, height: 640)
        window.contentView = NSHostingView(rootView: view)
        window.delegate = self
        window.center()
        return window
    }

    /// The bar is the app. Closing the window just gets it out of the way.
    func windowWillClose(_ notification: Notification) { if model?.page == .settings { showBar() } }

    private func addMenus() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let renderer = ImageRenderer(content: Mark(stroke: .black, dot: .black).frame(width: 16, height: 16))
        renderer.scale = 2
        let image = renderer.nsImage
        image?.isTemplate = true
        item.button?.image = image
        item.button?.setAccessibilityLabel("Nimble")
        item.menu = appMenu()
        menuItem = item

        let main = NSMenu()
        let app = NSMenuItem(), edit = NSMenuItem(), window = NSMenuItem()
        app.submenu = appMenu()
        // Without an Edit menu, pasting a key or password doesn't work.
        edit.submenu = NSMenu(title: "Edit")
        for (title, action, key) in [("Undo", "undo:", "z"), ("Cut", "cut:", "x"), ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a")] {
            edit.submenu?.addItem(withTitle: title, action: Selector((action)), keyEquivalent: key)
        }
        window.submenu = NSMenu(title: "Window")
        window.submenu?.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        window.submenu?.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m")
        main.items = [app, edit, window]
        NSApplication.shared.mainMenu = main
    }

    private func appMenu() -> NSMenu {
        let menu = NSMenu(title: "Nimble")
        menu.addItem(withTitle: "Open Nimble", action: #selector(openWindow), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Show or Hide Bar", action: #selector(toggleBar), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Nimble", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }

    @objc private func toggleBar() {
        guard let bar else { return }
        if bar.isVisible { bar.hide() } else { showBar() }
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        openWindow()
        return true
    }
}
