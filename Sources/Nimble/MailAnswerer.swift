import AppKit
import NimbleCore

/// Finds the email in Gmail, opens the reply box and types the answer. Never sends anything by itself.
@MainActor
struct MailAnswerer {
    struct OpenMail { let app: NSRunningApplication, sender: String, text: String, buttons: [AXUIElement] }
    private static let patience: Duration = .seconds(8), listPatience: Duration = .seconds(15), loading: Duration = .seconds(5), look: Duration = .milliseconds(60), secondTry: Duration = .milliseconds(1500), nextPress: Duration = .milliseconds(500)
    private static let elsewhere: Set<String> = ["com.apple.mail", "com.apple.MobileSMS", "com.microsoft.Outlook", "com.tinyspeck.slackmacgap", "net.whatsapp.WhatsApp", "com.microsoft.teams2", "com.hnc.Discord"]
    private static let elsewherePages = ["linkedin.", "slack.", "messenger.", "facebook.", "instagram.", "whatsapp.", "outlook.", "discord.", "teams.", "x.com", "mail.yahoo.", "icloud.", "reddit."]

    /// In another mail or chat app, the answer belongs there and the AI looks at the screen instead.
    static var isElsewhere: Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        if let id = app.bundleIdentifier, elsewhere.contains(id) { return true }
        guard let host = ScreenReader.isBrowser(app) ? ScreenReader.pageAddress(of: app)?.host() : nil else { return false }
        return elsewherePages.contains(where: host.contains)
    }

    static var page: URL? { NSWorkspace.shared.frontmostApplication.flatMap { ScreenReader.isBrowser($0) ? ScreenReader.pageAddress(of: $0) : nil } }

    /// The right email when it is open, or opened from the list in front. Nil when it has to be searched for.
    static func here(_ reply: MailReply) async throws -> OpenMail? {
        guard page?.host() == "mail.google.com", let app = NSWorkspace.shared.frontmostApplication else { return nil }
        var nodes = ScreenReader.nodes(of: app), items = nodes.map(\.item)
        // "Open my email, respond to Jerry": Gmail may still be loading.
        let deadline = ContinuousClock.now + loading
        while !items.contains(where: { $0.role == "AXRow" }), GmailPage.replyButton(in: items) == nil, .now < deadline {
            try await Task.sleep(for: look * 2)
            guard NSWorkspace.shared.frontmostApplication == app else { break }
            nodes = ScreenReader.nodes(of: app)
            items = nodes.map(\.item)
        }
        if reply.target != .latest, let mail = open(nodes, items, app, reply.name), reply.name.map({ GmailPage.isFrom($0, mail.sender) }) ?? true { return mail }
        guard reply.target != .open, let row = GmailPage.row(from: reply.name, in: items), isVisible(nodes[row].ref, in: app) else { return nil }
        return try await openFromList(reply)
    }

    /// Waits for the list, opens the newest match and waits until it can be answered.
    static func openFromList(_ reply: MailReply) async throws -> OpenMail {
        let deadline = ContinuousClock.now + listPatience // Gmail can take a while the first time.
        var clicked: ContinuousClock.Instant?, browser = NSWorkspace.shared.frontmostApplication.flatMap { ScreenReader.isBrowser($0) ? $0 : nil }, watch = Leaving()
        while ContinuousClock.now < deadline {
            try Task.checkCancellation()
            if let browser { try watch.check(browser) }
            if let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app), let page = ScreenReader.pageAddress(of: app) {
                browser = browser ?? app
                if page.host() == "accounts.google.com" || page.path().contains("about") { throw ActionError(message: "Log in to Gmail first, then say it again.") }
                let nodes = ScreenReader.nodes(of: app), items = nodes.map(\.item)
                if let mail = open(nodes, items, app, reply.name), clicked != nil || reply.name != nil, reply.name.map({ GmailPage.isFrom($0, mail.sender) }) ?? true { return mail }
                if clicked.map({ .now - $0 > secondTry }) ?? true, let row = GmailPage.row(from: reply.name, in: items), let frame = ScreenReader.frame(of: nodes[row].ref), isVisible(nodes[row].ref, in: app) {
                    InputSender.click(at: CGPoint(x: frame.midX, y: frame.midY))
                    clicked = .now
                }
            }
            try await Task.sleep(for: look)
        }
        throw ActionError(message: reply.name.map { "I can’t find an email from \($0)." } ?? "I can’t find that email.")
    }

    /// Only what can be seen is clicked, or the click would land on something else.
    private static func isVisible(_ row: AXUIElement, in app: NSRunningApplication) -> Bool {
        (ScreenReader.frame(of: row)?.width ?? 0) > 200 && isOnScreen(row, in: app)
    }

    private static func isOnScreen(_ node: AXUIElement, in app: NSRunningApplication) -> Bool {
        guard let frame = ScreenReader.frame(of: node), frame.width > 1, let window = ScreenReader.window(of: app).flatMap(ScreenReader.frame) else { return false }
        return window.contains(CGPoint(x: frame.midX, y: frame.midY))
    }

    /// The person left only when another app stays in front. A page that is loading, or Nimble itself, doesn't count.
    private struct Leaving {
        private static let limit: Duration = .milliseconds(1500)
        private var since: ContinuousClock.Instant?
        mutating func check(_ app: NSRunningApplication) throws {
            let front = NSWorkspace.shared.frontmostApplication
            guard let front, front != app, front != .current else { return since = nil }
            let start = since ?? .now
            since = start
            if .now - start > Self.limit { throw ActionError(message: "You went to another app, so I stopped there.") }
        }
    }

    private static func open(_ nodes: [ScreenReader.PageNode], _ items: [GmailPage.Item], _ app: NSRunningApplication, _ name: String?) -> OpenMail? {
        guard let button = GmailPage.replyButton(in: items) else { return nil }
        return OpenMail(app: app, sender: GmailPage.sender(in: items, looking: name), text: GmailPage.text(in: items), buttons: [button, GmailPage.top(in: items)].compactMap { $0 }.map { nodes[$0].ref })
    }

    // MARK: The reply box

    private static func box(in app: NSRunningApplication) -> AXUIElement? {
        guard let field = ScreenReader.focusedField(in: app), field.role == "AXTextArea", ScreenReader.isOnPage(field.ref) else { return nil }
        return field.ref
    }

    static func openBox(_ mail: OpenMail) async throws -> AXUIElement {
        if let box = box(in: mail.app) { return box }
        let deadline = ContinuousClock.now + patience
        var pressed = ContinuousClock.now
        _ = mail.buttons.first.map { AXUIElementPerformAction($0, kAXPressAction as CFString) }
        var tries = 1, watch = Leaving()
        while ContinuousClock.now < deadline {
            try await Task.sleep(for: look)
            try watch.check(mail.app)
            if let box = box(in: mail.app) { return box }
            guard .now - pressed > nextPress, tries < 6, NSWorkspace.shared.frontmostApplication == mail.app else { continue }
            // There are two Reply buttons, and while Gmail is busy it can miss a press. Some only listen to the mouse.
            let button = mail.buttons[tries % mail.buttons.count]
            if tries >= mail.buttons.count, let spot = mail.buttons.first(where: { isOnScreen($0, in: mail.app) }).flatMap(ScreenReader.frame) {
                InputSender.click(at: CGPoint(x: spot.midX, y: spot.midY))
            } else { _ = AXUIElementPerformAction(button, kAXPressAction as CFString) }
            (tries, pressed) = (tries + 1, .now)
        }
        throw ActionError(message: "Gmail didn’t open the reply.")
    }

    /// Puts the answer in, and keeps a signature that is already there. Something the person wrote themselves is never replaced.
    static func fill(_ text: String, replacing old: String?, in box: AXUIElement, of app: NSRunningApplication) async throws {
        try await bringBack(box, of: app)
        let there = plain(ScreenReader.written(in: box)), before = old.map(plain)
        if let before, !before.isEmpty, there.hasPrefix(before.prefix(40)) {
            _ = InputSender.press(KeyCombo("a", [.command]))
            try await Task.sleep(for: .milliseconds(40))
        } else if !there.isEmpty, !there.hasPrefix("--") { throw ActionError(message: "You already started a reply here, so I left it alone.") }
        guard NSWorkspace.shared.frontmostApplication == app, self.box(in: app) != nil else { throw ActionError(message: lostBox) }
        let lines = text.components(separatedBy: "\n")
        for (index, line) in lines.enumerated() {
            if index > 0 { _ = InputSender.press(KeyCombo("return")) }
            if !line.isEmpty { InputSender.type(line) }
        }
    }

    private static let lostBox = "The reply box closed before I could write in it. Say it once more."

    /// Gmail sometimes moves the cursor while the answer is being written, so it goes back into the box first.
    private static func bringBack(_ box: AXUIElement, of app: NSRunningApplication) async throws {
        var watch = Leaving()
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            try watch.check(app)
            if NSWorkspace.shared.frontmostApplication == app {
                if self.box(in: app) != nil { return }
                AXUIElementSetAttributeValue(box, kAXFocusedAttribute as CFString, kCFBooleanTrue)
            }
            try await Task.sleep(for: look)
        }
        throw ActionError(message: lostBox)
    }

    private static func plain(_ text: String) -> String { text.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
}
