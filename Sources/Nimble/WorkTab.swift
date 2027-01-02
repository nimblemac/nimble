import AppKit
import NimbleCore

/// Every task gets a new browser tab and then stays in it, so no tab the person had open is ever changed.
@MainActor
final class WorkTab {
    private var tab: AXUIElement?
    private var owner: NSRunningApplication?
    private var followsClick = false
    private var isNewTask = true
    /// The last address got a tab of its own.
    var hasNewTab: Bool { wasNewTab && tab != nil }
    /// Whether the last page got a new tab, or took the place of another page in Nimble's own.
    private var wasNewTab = false
    /// A page that was still opening when its task was dropped.
    private var late: Task<Void, Never>?
    private nonisolated static let patience: Duration = .seconds(2)
    private static let barWait: Duration = .milliseconds(500), leaveWait: Duration = .milliseconds(700)
    private static let closing: Duration = .milliseconds(600)
    private static let pollInterval: Duration = .milliseconds(30)

    var isInFront: Bool {
        guard let tab, let owner, NSWorkspace.shared.frontmostApplication == owner,
              let current = ScreenReader.selectedTab(of: owner) else { return false }
        return CFEqual(current, tab)
    }

    /// The next page opens in a new tab. The old one is remembered, for taking it back.
    func startTask() { isNewTask = true }

    /// Goes on in the tab that is in front, such as Gmail when the request is about Gmail.
    func useFrontTab() {
        guard let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app), let current = ScreenReader.selectedTab(of: app) else { return }
        (tab, owner, isNewTask, wasNewTab) = (current, app, false, false)
    }

    func open(_ url: URL) async throws {
        defer { isNewTask = false }
        if !isNewTask, ["http", "https"].contains(url.scheme?.lowercased()), try await bringForward() { return try await navigate(to: url) }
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

    // MARK: Closing

    struct Page { let tab: AXUIElement; let owner: NSRunningApplication }
    var page: Page? { if let tab, let owner { Page(tab: tab, owner: owner) } else { nil } }

    /// A tab of that website, by its address when it is in front and by its title when it isn't.
    func find(_ name: String) -> Page? {
        let wanted = name.lowercased().filter { $0.isLetter || $0.isNumber }
        let front = NSWorkspace.shared.frontmostApplication, browsers = NSWorkspace.shared.runningApplications.filter(ScreenReader.isBrowser).sorted { a, _ in a == front }
        for browser in browsers {
            if let host = ScreenReader.pageAddress(of: browser)?.host()?.lowercased(), host.split(separator: ".").contains(Substring(wanted)), let tab = ScreenReader.selectedTab(of: browser) { return Page(tab: tab, owner: browser) }
            if let tab = ScreenReader.tabs(of: browser).last(where: { ScreenReader.title(of: $0).lowercased().filter { $0.isLetter || $0.isNumber }.contains(wanted) }) { return Page(tab: tab, owner: browser) }
        }
        return nil
    }

    /// Closes only that tab, wherever the person is now, and brings them back to where they were.
    func close(_ page: Page) async throws {
        let front = NSWorkspace.shared.frontmostApplication
        guard try await bringForward(page), isInFront(page) else { throw ActionError(message: "It’s already closed.") }
        _ = InputSender.press(KeyCombo("w", [.command]))
        if let tab, CFEqual(tab, page.tab) { self.tab = nil }
        // The next page must not open while this one is going, or the tab beside it would be taken for the new one.
        _ = try await wait(for: Self.closing) { !ScreenReader.tabs(of: page.owner).contains { CFEqual($0, page.tab) } }
        if let front, front != page.owner {
            try await Task.sleep(for: .milliseconds(80))
            front.activate()
        }
    }

    /// The page of a dropped task, once it has finished opening. Otherwise it would appear by itself a moment later.
    func latePage() async -> Page? {
        guard let late else { return nil }
        self.late = nil
        await late.value
        return page
    }

    /// The browser's own way to get the last closed tab back.
    func reopen(_ page: Page) async throws {
        page.owner.activate()
        guard try await wait(until: { NSWorkspace.shared.frontmostApplication == page.owner }) else { throw ActionError(message: "I can't get that page back.") }
        _ = InputSender.press(KeyCombo("t", [.command, .shift]))
    }

    /// Some clicks and keys open a tab by themselves. Looked at afterwards, so nothing has to wait for it.
    func watchForNewTab(_ found: @escaping (Page) -> Void) {
        guard let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app) else { return }
        let count = ScreenReader.tabs(of: app).count, before = ScreenReader.selectedTab(of: app)
        Task {
            _ = try? await wait {
                guard ScreenReader.tabs(of: app).count > count, let now = ScreenReader.selectedTab(of: app), before.map({ !CFEqual($0, now) }) ?? true else { return false }
                found(Page(tab: now, owner: app))
                return true
            }
        }
    }

    private func isInFront(_ page: Page) -> Bool {
        NSWorkspace.shared.frontmostApplication == page.owner && ScreenReader.selectedTab(of: page.owner).map { CFEqual($0, page.tab) } == true
    }

    private func bringForward(_ page: Page) async throws -> Bool {
        if isInFront(page) { return true }
        guard !page.owner.isTerminated, AXUIElementPerformAction(page.tab, kAXPressAction as CFString) == .success else { return false }
        page.owner.activate()
        return try await wait { self.isInFront(page) }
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
        func hasOpened() -> Bool {
            guard let app = running(), NSWorkspace.shared.frontmostApplication == app, let now = ScreenReader.selectedTab(of: app),
                  before.map({ !CFEqual($0, now) }) ?? true else { return false }
            self.tab = now
            self.owner = app
            return true
        }
        do { _ = try await wait(until: hasOpened) } catch {
            late = Task { _ = try? await wait(for: Self.closing, until: hasOpened) }
            throw error
        }
    }

    func navigate(to url: URL) async throws {
        guard isInFront, let owner, InputSender.press(KeyCombo("l", [.command])) else { return try await openNew(url) }
        // Only ever written into the address bar. If that isn't ready in time, the page gets a new tab instead.
        var bar: AXUIElement?
        guard try await wait(for: Self.barWait, until: { bar = self.addressBar(of: owner); return bar != nil }), isInFront, let bar else { return try await openNew(url) }
        let old = ScreenReader.pageAddress(of: owner), address = url.absoluteString
        // All at once, like pasting. Typing is for browsers that don't allow that.
        if AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, address as CFString) != .success || !ScreenReader.currentValue(bar).contains(address) {
            _ = InputSender.press(KeyCombo("a", [.command]))
            InputSender.type(address + " ") // The space stops the browser from completing it to an older address.
            guard try await wait(for: Self.barWait, until: { ScreenReader.currentValue(bar).contains(address) }) else { return try await openNew(url) }
        }
        for _ in 0..<2 {
            guard isInFront else { return try await openNew(url) }
            _ = InputSender.press(KeyCombo("return"))
            if try await wait(for: Self.leaveWait, until: { self.addressBar(of: owner) == nil || ScreenReader.pageAddress(of: owner) != old }) {
                wasNewTab = false
                return
            }
        }
        try await openNew(url)
    }

    /// The box at the top of the browser, when it is ready for an address. Never a box on the page.
    private func addressBar(of app: NSRunningApplication) -> AXUIElement? {
        guard let field = ScreenReader.focusedField(in: app), ["AXTextField", "AXComboBox"].contains(field.role), !ScreenReader.isOnPage(field.ref) else { return nil }
        return field.ref
    }

    private func wait(for patience: Duration = WorkTab.patience, until isReady: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + patience
        while ContinuousClock.now < deadline {
            if isReady() { return true }
            try await Task.sleep(for: Self.pollInterval)
        }
        return false
    }
}
