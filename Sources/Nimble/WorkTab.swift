import AppKit
import NimbleCore

/// Keeps Nimble's web work in one browser tab. Only a tab Nimble opened itself is ever reused.
@MainActor
final class WorkTab {
    private var tab: AXUIElement?
    private var owner: NSRunningApplication?
    private var followsClick = false
    /// Whether the last page got a new tab, or took the place of another page in Nimble's own.
    private var wasNewTab = false
    private static let patience: Duration = .seconds(2)
    private static let pollInterval: Duration = .milliseconds(30)

    var isInFront: Bool {
        guard let tab, let owner, NSWorkspace.shared.frontmostApplication == owner,
              let current = ScreenReader.selectedTab(of: owner) else { return false }
        return CFEqual(current, tab)
    }

    func open(_ url: URL) async throws {
        if ["http", "https"].contains(url.scheme?.lowercased()), try await bringForward() { return try await navigate(to: url) }
        try await openNew(url)
    }

    /// Closes the tab it opened, or goes back to the page before.
    func takeBack() async throws {
        guard try await bringForward() else { throw ActionError(message: "I can't get back to that page.") }
        _ = InputSender.press(wasNewTab ? KeyCombo("w", [.command]) : KeyCombo("[", [.command]))
    }

    /// Where a link leads, if following it in this tab is safe. Links within the same page need a real click.
    func destination(of link: ScreenElement) -> URL? {
        guard link.role == "AXLink", isInFront, let owner, let url = ScreenReader.address(of: link.ref),
              ["http", "https"].contains(url.scheme?.lowercased()), let page = ScreenReader.pageAddress(of: owner),
              url.host() != page.host() || url.path() != page.path() else { return nil }
        return url
    }

    /// Some buttons open a tab anyway, such as a bank's check. Follow it there, and leave the old one open because it may be needed.
    func willClick() { followsClick = isInFront }

    func catchUp() {
        guard followsClick, let owner, NSWorkspace.shared.frontmostApplication == owner else { return }
        followsClick = false
        if let current = ScreenReader.selectedTab(of: owner) { tab = current }
    }

    private func bringForward() async throws -> Bool {
        if isInFront { return true }
        guard let tab, let owner, !owner.isTerminated,
              AXUIElementPerformAction(tab, kAXPressAction as CFString) == .success else { return false }
        owner.activate()
        return try await wait { self.isInFront }
    }

    private func openNew(_ url: URL) async throws {
        tab = nil
        followsClick = false
        wasNewTab = true
        let browser = NSWorkspace.shared.urlForApplication(toOpen: url)
        func running() -> NSRunningApplication? {
            NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == browser?.path && ScreenReader.isBrowser($0) }
        }
        let before = running().flatMap(ScreenReader.selectedTab)
        guard NSWorkspace.shared.open(url) else { throw ActionError(message: "I couldn't open that address.") }
        guard browser != nil, ["http", "https"].contains(url.scheme?.lowercased()) else { return } // Folders and settings have no tab.
        _ = try await wait {
            guard let app = running(), NSWorkspace.shared.frontmostApplication == app, let now = ScreenReader.selectedTab(of: app),
                  before.map({ !CFEqual($0, now) }) ?? true else { return false }
            self.tab = now
            self.owner = app
            return true
        }
    }

    func navigate(to url: URL) async throws {
        guard isInFront, InputSender.press(KeyCombo("l", [.command])) else { return try await openNew(url) }
        try await Task.sleep(for: .milliseconds(80))
        guard isInFront else { return try await openNew(url) }
        wasNewTab = false
        InputSender.type(url.absoluteString + " ") // The space stops the browser from completing it to an older address.
        try await Task.sleep(for: .milliseconds(40))
        _ = InputSender.press(KeyCombo("return"))
    }

    private func wait(until isReady: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + Self.patience
        while ContinuousClock.now < deadline {
            if isReady() { return true }
            try await Task.sleep(for: Self.pollInterval)
        }
        return false
    }
}
