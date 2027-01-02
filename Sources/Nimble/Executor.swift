import AppKit
import NimbleCore

struct ActionError: LocalizedError {
    let message: String
    /// Nimble couldn't work out what was meant by itself, so the AI may try.
    var isUnclear = false
    var errorDescription: String? { message }
}

/// The rest is up to the person, such as a password. The AI isn't asked what it thinks about that.
struct NeedsPerson: Error { let message: String }

/// What the person sees before approving, and the exact control it refers to.
struct PreparedAction {
    let command: Command
    let target: ScreenElement?
    let app: NSRunningApplication?
    let summary: String
    let needsConfirmation: Bool
    let mustAskEveryTime: Bool
}

@MainActor
final class Executor {
    private let catalog: AppCatalog
    private let workTab = WorkTab()
    let mac = MacActions()
    /// What the last action has to say, such as the time. Shown instead of its name.
    private(set) var reply: String?
    #if NIMBLE_TOOLS
    /// For measuring. Called at the moment a task would start, instead of doing it.
    var willStart: (() -> Void)?
    var isOnOwnTab: Bool { workTab.isInFront }
    #endif
    private(set) var numbered: [ScreenElement] = []
    /// Spoken numbers mean labels only while the labels are on screen.
    var areNumbersVisible = false
    private static let launchTimeout: Duration = .seconds(8)
    private static let pollInterval: Duration = .milliseconds(15)
    private static let scrollPixels: [ScrollAmount: Int32] = [.small: 200, .page: 700, .end: 100_000]

    init(catalog: AppCatalog) { self.catalog = catalog }

    private(set) var texts: [String] = []
    /// Where the last window picture sits on screen, to turn picture spots into clicks.
    var pictureFrame: CGRect?
    private var pressed: [AXUIElement] = []
    /// The page asked for last, so results are never taken from the page before it.
    private var awaitedPage: URL?
    private static let resultWait: Duration = .seconds(5)
    private static let resultCheck: Duration = .milliseconds(50)

    /// How to take back each thing done for this request, and for the one before it. Nil means it can't be.
    private var steps: [TakeBack?] = []
    private var stepsBefore: [TakeBack?] = []

    /// Everything Nimble opened that "close it" can close, the newest last. Closing gives back a way to open it again.
    private var opened: [Opened] = []
    private var ended: (count: Int, at: ContinuousClock.Instant)?
    private struct Opened { var page: WorkTab.Page?; let close: () async throws -> TakeBack? }
    /// The tabs opened for the task going on now.
    private var taskPages: [WorkTab.Page] = []
    private static let openedKept = 20

    /// The person's own words for this request, so the safety check knows what they asked for.
    private(set) var request = ""
    private static let shortReply = 4
    /// Said after doing their part, such as a login. The page they did it on is still the right one.
    private static let goingOn: Set<String> = ["continue", "go on", "keep going", "carry on", "done", "i'm done", "okay continue", "ok continue", "yes", "next"]
    /// The dates they said last, so a correction counts and an old request doesn't.
    private var saidDates: [DayMonth] = []
    private var hasWarnedAboutPage = false
    /// Every date they have said since Nimble opened, because a later request may mean the same days.
    private var everSaid: [DayMonth] = []

    /// A short reply such as "continue" or "yes, that one" still belongs to the request before it.
    /// `isNewTask` is false when the AI takes over something Nimble has already started.
    func begin(_ words: String, isNewTask: Bool = true) {
        if isNewTask, !Self.goingOn.contains(words.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))) { workTab.startTask(); taskPages = [] }
        pressed = []
        stepsBefore = steps
        steps = []
        let isReply = words.split(separator: " ").count <= Self.shortReply
        request = isReply ? "\(request) \(words)" : words
        if !isReply { saidDates = [] }
        hasWarnedAboutPage = false
        noteDates(words)
    }

    func add(_ words: String) { request += " \(words)"; noteDates(words) }

    private func noteDates(_ words: String) {
        let dates = DayMonth.said(in: words)
        if !dates.isEmpty { saidDates = dates; everSaid += dates }
    }

    func readScreen() async -> [ScreenElement] {
        guard let app = NSWorkspace.shared.frontmostApplication else { return [] }
        workTab.catchUp()
        let screen = await ScreenReader.snapshot(of: app)
        numbered = screen.controls
        texts = screen.texts
        return numbered
    }

    /// Works out the target first, so the safety check sees the real button name.
    func prepare(_ command: Command, isFromAI: Bool) async throws -> PreparedAction {
        let app = NSWorkspace.shared.frontmostApplication
        let field = app.flatMap(ScreenReader.focusedField)
        // Return in a one-line box searches or moves on. In a big text box it may send a message.
        let isHarmless = ["AXTextField", "AXComboBox", "AXPopUpButton"].contains(field?.role)
        var target = try await findTarget(command, isFromAI: isFromAI)
        try refusePrivate(command, target, field, isFromAI: isFromAI)
        if isFromAI { try refuseWrongKind(command, target); try refuseMadeUpDate(command) }
        let spot = controlUnder(command)
        if isFromAI, let app { target = try await lookAtPage(command, target, spot, field, in: app) ?? target }
        let policy = RiskPolicy(frontmostBundleID: app?.bundleIdentifier, isFromAI: isFromAI, isReturnHarmless: isHarmless,
                                asksEveryTime: Preferences.shared.asksEveryTime, control: Self.kind((target ?? spot)?.role), request: request)
        let checks = Self.checks(command, target, spot) + Self.pressedButton(command, field)
        for case .refuse(let reason) in checks.map(policy.verdict) { throw ActionError(message: reason) }
        return PreparedAction(command: command, target: target, app: app,
                              summary: Self.describe(Self.shown(command, target, spot), in: app?.localizedName),
                              needsConfirmation: checks.contains(where: policy.needsConfirmation),
                              mustAskEveryTime: checks.contains(where: policy.mustAskEveryTime))
    }

    private func refuseMadeUpDate(_ command: Command) throws {
        let text: String
        switch command {
        case .searchWeb(let words), .openURL(let words), .type(let words), .fill(_, let words): text = words
        default: return
        }
        let screen = texts + numbered.flatMap { [$0.label, $0.near, $0.value] }
        guard let date = MadeUpDate.found(in: text, request: request, said: everSaid, screen: screen) else { return }
        throw ActionError(message: "The person never said \(date). Do it again without any date.")
    }

    /// Passwords, cards, cookies and dates are checked here, on the page as it is now. Returns another control when that one is the better choice.
    private func lookAtPage(_ command: Command, _ target: ScreenElement?, _ spot: ScreenElement?,
                            _ field: (ref: AXUIElement, role: String, label: String)?, in app: NSRunningApplication) async throws -> ScreenElement? {
        let names = (Self.checks(command, target, spot) + Self.pressedButton(command, field)).compactMap(Self.watchedName)
        let submits = Self.submits(command, field)
        guard submits || !names.isEmpty else { return nil }
        let screen = await ScreenReader.snapshot(of: app)
        let page = PageGuard(controls: screen.controls.map { .init(role: $0.role, label: $0.label, near: $0.near, value: $0.value, isPrivate: $0.isPrivate, isEmpty: $0.isEmpty) },
                             texts: screen.texts, request: request, saidDates: saidDates)
        let pressed = target?.ref ?? spot?.ref ?? field?.ref
        let place = pressed.flatMap { ref in screen.controls.firstIndex { CFEqual($0.ref, ref) } }
        let rulings = submits ? [place.map(page.submitting) ?? .go] : names.map { page.clicking($0, at: place) }
        for ruling in rulings {
            switch ruling {
            case .go: continue
            case .instead(let index): return screen.controls[index]
            case .person(let message): throw NeedsPerson(message: message)
            case .fix(let advice, let message):
                if hasWarnedAboutPage { throw NeedsPerson(message: message) }
                hasWarnedAboutPage = true
                throw ActionError(message: advice)
            }
        }
        return nil
    }

    private static func watchedName(_ check: Command) -> String? {
        let name: String
        switch check {
        case .click(let label): name = label
        case .clickAt(_, _, let claim): name = claim
        default: return nil
        }
        return PageGuard.isWatched(name) ? name : nil
    }

    /// Return in a one-line box sends the whole form.
    private static func submits(_ command: Command, _ field: (ref: AXUIElement, role: String, label: String)?) -> Bool {
        guard case .press(let combo) = command, ["return", "enter"].contains(combo.key) else { return false }
        return ["AXTextField", "AXComboBox"].contains(field?.role)
    }

    /// The real button name, the text beside it and the AI's description are each checked, so none can hide another.
    private static func checks(_ command: Command, _ target: ScreenElement?, _ spot: ScreenElement?) -> [Command] {
        switch (command, target) {
        case (.fill, _), (.choose, _): return [command]
        case (.clickNumber(_, let claim), let target?):
            let names = [target.label, target.near].filter { !$0.isEmpty }
            let known = (names + [claim]).filter { !$0.isEmpty }
            return known.isEmpty ? [.click("")] : known.map { .click($0) }
        case (_, let target?): return [.click(target.label)]
        default: return [command] + (spot.map { [.click($0.label)] } ?? [])
        }
    }

    private static func kind(_ role: String?) -> RiskPolicy.Control {
        switch role {
        case "AXLink": .link
        case "AXCheckBox", "AXRadioButton", "AXTextField", "AXComboBox", "AXPopUpButton": .choice
        default: .button
        }
    }

    /// Return and space press whichever button is selected, so that button's name counts as well.
    private static func pressedButton(_ command: Command, _ field: (ref: AXUIElement, role: String, label: String)?) -> [Command] {
        guard case .press(let combo) = command, ["return", "enter", "space"].contains(combo.key),
              let field, ["AXButton", "AXLink"].contains(field.role), !field.label.isEmpty else { return [] }
        return [.click(field.label)]
    }

    /// The person sees the control's real name whenever it has one.
    private static func shown(_ command: Command, _ target: ScreenElement?, _ spot: ScreenElement?) -> Command {
        switch command {
        case .fill, .choose: command
        case .clickNumber(_, let claim): .click(target.flatMap { $0.label.isEmpty ? nil : $0.label } ?? claim)
        case .clickAt: spot.flatMap { $0.label.isEmpty ? nil : .click($0.label) } ?? command
        default: target.map { .click($0.label) } ?? command
        }
    }

    /// Filling clicks first, so it must never be aimed at a button.
    private func refuseWrongKind(_ command: Command, _ target: ScreenElement?) throws {
        let allowed: Set<String>
        switch command {
        case .fill: allowed = ["AXTextField", "AXTextArea", "AXComboBox", "AXSearchField"]
        case .choose: allowed = ["AXPopUpButton", "AXComboBox", "AXMenuButton"]
        default: return
        }
        if let target, !allowed.contains(target.role) { throw ActionError(message: "That isn't a box you can fill. Click it instead.") }
    }

    /// Card details and passwords are always typed by hand, also when the person says them out loud.
    private func refusePrivate(_ command: Command, _ target: ScreenElement?,
                               _ field: (ref: AXUIElement, role: String, label: String)?, isFromAI: Bool) throws {
        let isPrivate = switch command {
        case .fill, .choose: target.map { ScreenReader.isPrivate($0.ref, $0.label + " " + $0.near) } ?? false
        case .type: field.map { ScreenReader.isPrivate($0.ref, $0.label) } ?? false
        default: false
        }
        guard isPrivate else { return }
        if isFromAI { throw NeedsPerson(message: PageGuard.privateNote) }
        throw ActionError(message: "That's a private field. Type it yourself.")
    }

    /// The real control under a picture click, not just how the AI described it.
    private func controlUnder(_ command: Command) -> ScreenElement? {
        guard case .clickAt(let x, let y, _) = command, let point = place(Spot(x, y)) else { return nil }
        return ScreenReader.control(at: point)
    }

    private func place(_ spot: Spot) -> CGPoint? {
        pictureFrame.map { CGPoint(x: $0.minX + $0.width * Double(spot.x) / 1000, y: $0.minY + $0.height * Double(spot.y) / 1000) }
    }

    func run(_ action: PreparedAction) async throws {
        reply = nil
        if action.command == .undoLast { return try await takeBackLast() }
        if action.command == .closeLast {
            guard let close = opened.popLast()?.close else { throw ActionError(message: "I haven’t opened anything. Say “close tab” for this one.") }
            return steps.append(try await close())
        }
        if case .closeOpened(let count) = action.command { return try await closeOpened(count) }
        if case .closeSite(let name) = action.command { return steps.append(try await closeSite(name)) }
        let step = takeBack(for: action)
        #if NIMBLE_TOOLS
        if let willStart { return willStart() }
        #endif
        if action.command == .press(KeyCombo("t", [.command])) { workTab.watchForNewTab { [weak self] in self?.remember($0) } }
        if case .openResult = action.command { workTab.watchForNewTab { [weak self] in self?.remember($0) } }
        try await carryOut(action)
        rememberOpened(action.command)
        if !Self.changesNothing(action.command) { steps.append(step) }
    }

    private func carryOut(_ action: PreparedAction) async throws {
        switch (action.command, action.target) {
        case (.fill(_, let text), let target?) where Self.isSearchBox(target.label + " " + target.near) && WebAddress.read(text) != nil:
            return try await openURL(WebAddress.read(text) ?? text) // A known address is opened, never searched for.
        case (.fill(_, let text), let target?): return try await fill(target, with: text, in: action.app)
        case (.choose(_, let text), let target?): return try await choose(text, from: target)
        case (_, let target?):
            // Many links would open yet another tab, so go there in this one. A second try is a real click.
            if !wasPressed(target), let url = workTab.destination(of: target) {
                pressed.append(target.ref)
                return try await workTab.navigate(to: url)
            }
            workTab.willClick()
            return try click(target, in: action.app)
        default: break
        }
        switch action.command {
        case .openApp(let name): try await open(name)
        case .quitApp(let name): try quit(name)
        case .openURL(let text): try await openURL(text)
        case .searchWeb(let query):
            var parts = URLComponents(string: "https://www.google.com/search")
            parts?.queryItems = [URLQueryItem(name: "q", value: query)]
            try await openURL(parts?.string ?? "")
        case .clickAt(let x, let y, _):
            guard let point = place(Spot(x, y)) else { throw ActionError(message: "Look at a picture first.") }
            workTab.willClick()
            InputSender.click(at: point)
        case .drag(let from, let to, _):
            guard let start = place(from), let end = place(to) else { throw ActionError(message: "Look at a picture first.") }
            try await InputSender.drag(from: start, to: end)
        case .wait: try await Task.sleep(for: .seconds(1))
        case .type(let text):
            if let address = WebAddress.read(text), let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app), ScreenReader.focusedField(in: app).map({ Self.isSearchBox($0.label) }) ?? true {
                return try await openURL(address)
            }
            InputSender.type(text)
        case .press(let combo):
            guard InputSender.press(combo) else { throw ActionError(message: "I don't know the \(combo.key) key.") }
        case .scroll(let direction, let amount): scroll(direction, amount)
        case .placeWindow(let placement): try place(placement)
        case .volume(let change): try setVolume(change)
        case .media(let change): InputSender.press(change)
        case .mac(let thing): reply = try await mac.run(thing)
        case .showNumbers, .stop, .undoLast, .closeLast, .closeOpened, .closeSite, .click, .clickNumber, .fill, .choose, .openResult: break
        }
    }

    private func findTarget(_ command: Command, isFromAI: Bool) async throws -> ScreenElement? {
        switch command {
        case .clickNumber(let number, _) where !isFromAI && !areNumbersVisible:
            return try await findTarget(.click(String(number)), isFromAI: false)
        case .clickNumber(let number, _), .fill(let number, _), .choose(let number, _):
            guard numbered.indices.contains(number - 1) else { throw ActionError(message: "There's no number \(number).") }
            return numbered[number - 1]
        case .click(let label):
            let elements = await readScreen()
            switch LabelMatcher.best(label, in: elements.map(\.label)) {
            case .one(let index): return elements[index]
            case .many(let matches):
                numbered = matches.map { elements[$0] }
                throw Ambiguous()
            case .none: throw ActionError(message: "I can't see “\(label)”. Say “show numbers” to pick.", isUnclear: true)
            }
        case .openResult(let number): return try await findResult(number)
        default: return nil
        }
    }

    /// Waits for the results to appear, then takes the one asked for.
    private func findResult(_ number: Int) async throws -> ScreenElement {
        let start = NSWorkspace.shared.frontmostApplication, deadline = ContinuousClock.now + (awaitedPage == nil ? .zero : Self.resultWait)
        defer { awaitedPage = nil }
        while true {
            if let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app), let page = ScreenReader.pageAddress(of: app),
               awaitedPage.map({ ResultLinks.isShowing($0, on: page) }) ?? true {
                if let result = ScreenReader.result(number, on: page, in: app) { return result }
            }
            if awaitedPage != nil, hasSwitchedApp(since: start) { throw ActionError(message: "You switched apps, so I stopped there.") }
            guard ContinuousClock.now < deadline else { throw ActionError(message: "I can't see that one on this page.", isUnclear: true) }
            try await Task.sleep(for: Self.resultCheck)
        }
    }

    /// Going to another app halfway means the person is busy there, so nothing should happen in it.
    private func hasSwitchedApp(since start: NSRunningApplication?) -> Bool {
        start.map(ScreenReader.isBrowser) == true && NSWorkspace.shared.frontmostApplication != start
    }

    struct Ambiguous: Error {}

    private func fill(_ target: ScreenElement, with text: String, in app: NSRunningApplication?) async throws {
        try click(target, in: app)
        try await Task.sleep(for: .milliseconds(70))
        _ = InputSender.press(KeyCombo("a", [.command]))
        try await Task.sleep(for: .milliseconds(25))
        InputSender.type(text)
    }

    /// Picks from a drop-down by typing the option, then checks that it took.
    private func choose(_ option: String, from target: ScreenElement) async throws {
        AXUIElementSetAttributeValue(target.ref, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        try await Task.sleep(for: .milliseconds(120))
        for character in option { // Drop-downs match key by key, so "10" sent at once can be missed.
            InputSender.type(String(character))
            try await Task.sleep(for: .milliseconds(25))
        }
        try await Task.sleep(for: .milliseconds(250))
        guard ScreenReader.currentValue(target.ref).lowercased().contains(option.lowercased()) else {
            throw ActionError(message: "“\(option)” didn't get selected. Open the menu by clicking it instead.")
        }
    }

    private func click(_ target: ScreenElement, in app: NSRunningApplication?) throws {
        // The page may have moved since it was read, so use the control's current position.
        guard let frame = ScreenReader.frame(of: target.ref) else {
            throw ActionError(message: "That button has gone. Please try again.")
        }
        // Some web buttons accept a press but ignore it, so a second try uses the mouse.
        let isRepeat = wasPressed(target)
        pressed.append(target.ref)
        let isField = ["AXTextField", "AXTextArea", "AXComboBox"].contains(target.role)
        if !isRepeat, !isField, AXUIElementPerformAction(target.ref, kAXPressAction as CFString) == .success { return }
        app?.activate()
        InputSender.click(at: CGPoint(x: frame.midX, y: frame.midY))
    }

    private static func isSearchBox(_ label: String) -> Bool { ["search", "address", "url"].contains(where: label.lowercased().contains) }

    private func wasPressed(_ target: ScreenElement) -> Bool { pressed.contains { CFEqual($0, target.ref) } }

    private func open(_ name: String) async throws {
        guard let url = catalog.urls.first(where: { $0.key.lowercased() == name.lowercased() })?.value else {
            if let site = WebAddress.named(name) { return try await openURL(site) }
            throw ActionError(message: "I can't find an app called \(name).")
        }
        let app = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
        let deadline = ContinuousClock.now + Self.launchTimeout
        while NSWorkspace.shared.frontmostApplication != app, ContinuousClock.now < deadline {
            try await Task.sleep(for: Self.pollInterval)
        }
        guard NSWorkspace.shared.frontmostApplication == app else {
            throw ActionError(message: "\(name) didn't come to the front.")
        }
    }

    private func quit(_ name: String) throws {
        guard let url = catalog.urls[name],
              let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleURL?.path == url.path })
        else { throw ActionError(message: "\(name) isn't open.") }
        app.terminate()
    }

    private func openURL(_ text: String) async throws {
        guard let url = URL(string: text) else { throw ActionError(message: "I couldn't open that address.") }
        awaitedPage = nil
        try await workTab.open(url)
        awaitedPage = url
    }

    private func scroll(_ direction: Direction, _ amount: ScrollAmount) {
        let window = NSWorkspace.shared.frontmostApplication.flatMap(ScreenReader.window).flatMap(ScreenReader.frame)
        let point = window.map { CGPoint(x: $0.midX, y: $0.midY) } ?? CGEvent(source: nil)?.location ?? .zero
        InputSender.scroll(direction, pixels: Self.scrollPixels[amount] ?? 700, at: point)
    }

    private func place(_ placement: WindowPlacement) throws {
        guard let app = NSWorkspace.shared.frontmostApplication, let window = ScreenReader.window(of: app),
              let current = ScreenReader.frame(of: window), let main = NSScreen.screens.first
        else { throw ActionError(message: "There's no window to move.") }
        if placement == .minimize {
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
            return
        }
        // Browsers animate and misplace windows while page sharing is on.
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                                     "AXEnhancedUserInterface" as CFString, kCFBooleanFalse)
        // Accessibility measures from the top left, AppKit from the bottom left.
        let areas = NSScreen.screens.map { screen -> CGRect in
            let area = screen.visibleFrame
            return CGRect(x: area.minX, y: main.frame.height - area.maxY, width: area.width, height: area.height)
        }
        let center = CGPoint(x: current.midX, y: current.midY)
        let area = areas.first { $0.contains(center) } ?? areas[0]
        let half = area.divided(atDistance: area.width / 2, from: .minXEdge)
        let frame = switch placement {
        case .left: half.slice
        case .right: half.remainder
        case .full, .minimize: area
        case .center: CGRect(x: area.midX - current.width / 2, y: area.midY - current.height / 2,
                             width: current.width, height: current.height)
        }
        Self.setFrame(frame, of: window)
    }

    private static func setFrame(_ frame: CGRect, of window: AXUIElement) {
        var origin = frame.origin, size = frame.size
        for _ in 0..<2 { // Some apps limit the size until the window has moved.
            if let value = AXValueCreate(.cgPoint, &origin) {
                AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value)
            }
            if let value = AXValueCreate(.cgSize, &size) {
                AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value)
            }
        }
    }

    // MARK: Email

    private static let mailWait: Duration = .seconds(8)
    private static let suggestionWait: Duration = .milliseconds(1200)

    /// Waits for Gmail's window for a new email. With a name instead of an address, Gmail's own suggestion is picked.
    /// Returns the address it will go to, or nil when that isn't certain.
    func prepareMail(_ mail: MailRequest) async throws -> (app: NSRunningApplication, address: String?) {
        let start = NSWorkspace.shared.frontmostApplication, deadline = ContinuousClock.now + Self.mailWait
        func compose() throws -> NSRunningApplication? {
            guard let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app), let page = ScreenReader.pageAddress(of: app) else { return nil }
            if page.host() == "accounts.google.com" || page.path().contains("about") { throw ActionError(message: "Log in to Gmail first, then say it again.") }
            guard page.host() == "mail.google.com", !ScreenReader.isLoading(app), let field = ScreenReader.focusedField(in: app), ["AXTextField", "AXTextArea", "AXComboBox"].contains(field.role) else { return nil }
            return app
        }
        while true {
            if let app = try compose() {
                if mail.isAddress { return (app, mail.to) }
                InputSender.type(mail.to)
                try await Task.sleep(for: Self.suggestionWait)
                guard try compose() == app else { throw ActionError(message: "You switched apps, so I stopped there.") }
                _ = InputSender.press(KeyCombo("return"))
                try await Task.sleep(for: .milliseconds(400))
                let screen = await ScreenReader.snapshot(of: app)
                return (app, MailAddress.found(for: mail.to, in: screen.controls.flatMap { [$0.label, $0.near, $0.value] } + screen.texts))
            }
            if hasSwitchedApp(since: start) { throw ActionError(message: "You switched apps, so I stopped there.") }
            guard ContinuousClock.now < deadline else { throw ActionError(message: "Gmail didn't open a new email.", isUnclear: true) }
            try await Task.sleep(for: Self.resultCheck)
        }
    }

    /// Gmail's own shortcut for sending, only while that email is still in front.
    func sendMail(in app: NSRunningApplication) async throws {
        guard NSWorkspace.shared.frontmostApplication == app, ScreenReader.pageAddress(of: app)?.host() == "mail.google.com", workTab.isInFront else {
            throw ActionError(message: "The email isn't in front anymore. It's saved in your drafts.")
        }
        _ = InputSender.press(KeyCombo("return", [.command]))
        steps.append(nil) // A sent email can't be taken back.
    }

    func stayInFrontTab() { workTab.useFrontTab() }

    /// Only while the reply box itself has the cursor, so nothing else can be sent.
    func sendReply(in app: NSRunningApplication) async throws {
        guard NSWorkspace.shared.frontmostApplication == app, ScreenReader.pageAddress(of: app)?.host() == "mail.google.com", ScreenReader.focusedField(in: app)?.role == "AXTextArea" else {
            throw ActionError(message: "The reply isn't in front anymore. It's saved in your drafts.")
        }
        _ = InputSender.press(KeyCombo("return", [.command]))
        steps.append(nil)
    }

    // MARK: Taking back

    typealias TakeBack = () async throws -> Void

    private static func changesNothing(_ command: Command) -> Bool {
        switch command {
        case .showNumbers, .stop, .wait, .scroll, .undoLast, .closeLast, .closeOpened, .closeSite, .mac(.tell), .mac(.say), .mac(.browser): true
        default: false
        }
    }

    /// Looks at how things are now, before they change. Nil for what can't be undone, such as a click or a sent message.
    private func takeBack(for action: PreparedAction) -> TakeBack? {
        guard action.target == nil else { return nil }
        let front = NSWorkspace.shared.frontmostApplication
        switch action.command {
        case .openApp(let name):
            let url = catalog.urls.first { $0.key.lowercased() == name.lowercased() }?.value
            func running() -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == url?.path } }
            let wasOpen = running() != nil
            return { if !wasOpen { running()?.terminate() }; front?.activate() }
        case .quitApp(let name): return { [weak self] in try await self?.open(name) }
        case .openURL, .searchWeb: return { [weak self] in try await self?.workTab.takeBack() }
        case .volume:
            guard let sound = Self.sound() else { return nil }
            return { try Self.script("set volume output volume \(sound.level) output muted \(sound.isMuted)") }
        case .mac(.volume), .mac(.unmute):
            guard let sound = Self.sound() else { return nil }
            return { try Self.script("set volume output volume \(sound.level) output muted \(sound.isMuted)") }
        case .mac(.darkMode(let isOn)): return { [mac] in _ = try await mac.run(.darkMode(!isOn)) }
        case .mac(.wifi(let isOn)): return { [mac] in _ = try await mac.run(.wifi(!isOn)) }
        case .mac(.brighter): return { [mac] in _ = try await mac.run(.darker) }
        case .mac(.darker): return { [mac] in _ = try await mac.run(.brighter) }
        case .media(.playPause): return { InputSender.press(.playPause) }
        case .placeWindow:
            guard let window = front.flatMap(ScreenReader.window), let frame = ScreenReader.frame(of: window) else { return nil }
            return {
                AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
                Self.setFrame(frame, of: window)
                front?.activate()
            }
        default: return nil
        }
    }

    private func rememberOpened(_ command: Command) {
        switch command {
        case .openApp(let name): remember(nil) { [weak self] in
            try self?.quit(name)
            return { [weak self] in try await self?.open(name) }
        }
        case .openURL(let text):
            if workTab.hasNewTab, let page = workTab.page { return remember(page) }
            // A folder or a settings page is a window of its own.
            guard let url = URL(string: text), !["http", "https"].contains(url.scheme?.lowercased()),
                  let app = NSWorkspace.shared.urlForApplication(toOpen: url).flatMap({ Bundle(url: $0)?.bundleIdentifier }) else { return }
            remember(nil) { [weak self] in
                guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: app).first else { throw ActionError(message: "It’s already closed.") }
                if app == "com.apple.finder" {
                    guard NSWorkspace.shared.frontmostApplication == running else { throw ActionError(message: "Go to that window first, then say it again.") }
                    _ = InputSender.press(KeyCombo("w", [.command]))
                } else { running.terminate() }
                return { [weak self] in try await self?.openURL(text) }
            }
        case .searchWeb: if workTab.hasNewTab, let page = workTab.page { remember(page) }
        default: break
        }
    }

    private func remember(_ page: WorkTab.Page) {
        taskPages.append(page)
        remember(page) { [weak self] in
            try await self?.workTab.close(page)
            return { [weak self] in try await self?.workTab.reopen(page) }
        }
    }

    private func remember(_ page: WorkTab.Page?, _ close: @escaping () async throws -> TakeBack?) {
        opened = (opened + [Opened(page: page, close: close)]).suffix(Self.openedKept)
    }

    /// Skips what the person closed themselves, and counts what ending a task closed a moment ago.
    private func closeOpened(_ count: Int?) async throws {
        let already = ended.map { .now - $0.at < .seconds(3) ? $0.count : 0 } ?? 0, wanted = count ?? .max
        ended = nil
        var closed = already
        while closed < wanted, let last = opened.popLast() {
            try Task.checkCancellation()
            guard let back = try? await last.close() else { continue }
            steps.append(back)
            closed += 1
        }
        guard closed > 0 else { throw ActionError(message: "I haven’t opened any tabs. Say “close tab” for this one.") }
        reply = closed == 1 ? "Closed it" : closed == 2 ? "Closed both" : "Closed \(closed)"
    }

    /// The one in front first, then any other tab with that name.
    private func closeSite(_ name: String) async throws -> TakeBack? {
        guard let page = workTab.find(name) else { reply = "No \(name.capitalized) tab is open"; return nil }
        opened.removeAll { $0.page.map { CFEqual($0.tab, page.tab) } ?? false }
        try await workTab.close(page)
        return { [weak self] in try await self?.workTab.reopen(page) }
    }

    /// Closes only the tabs a dropped task opened. Tabs the person had themselves are never touched. "Undo that" brings them back.
    func closeTask() async {
        let pages = taskPages + (await workTab.latePage().map { [$0] } ?? [])
        taskPages = []
        var back: [TakeBack?] = []
        for page in pages.reversed() {
            opened.removeAll { $0.page.map { CFEqual($0.tab, page.tab) } ?? false }
            guard (try? await workTab.close(page)) != nil else { continue } // Already closed.
            back.append { [weak self] in try await self?.workTab.reopen(page) }
        }
        if !back.isEmpty { steps = back; ended = (back.count, .now) }
    }

    /// The newest first. If one part can't be taken back, nothing is touched, so nobody is left halfway.
    private func takeBackLast() async throws {
        guard !stepsBefore.isEmpty else { throw ActionError(message: "There's nothing to take back.") }
        let all = stepsBefore.compactMap { $0 }
        guard all.count == stepsBefore.count else { throw ActionError(message: "That one can't be taken back.") }
        stepsBefore = []
        for step in all.reversed() { try await step() }
    }

    private static func sound() -> (level: Int, isMuted: Bool)? {
        var error: NSDictionary?
        let said = NSAppleScript(source: "set s to get volume settings\nreturn {output volume of s, output muted of s}")?.executeAndReturnError(&error)
        guard error == nil, let level = said?.atIndex(1), let muted = said?.atIndex(2) else { return nil }
        return (Int(level.int32Value), muted.booleanValue)
    }

    private static func script(_ source: String) throws {
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if error != nil { throw ActionError(message: "I couldn't change the volume.") }
    }

    private func setVolume(_ change: VolumeChange) throws {
        let source = switch change {
        case .up: "set volume output volume ((output volume of (get volume settings)) + 12)"
        case .down: "set volume output volume ((output volume of (get volume settings)) - 12)"
        case .mute: "set volume output muted not (output muted of (get volume settings))"
        }
        try Self.script(source)
    }

    private static func describe(_ command: Command, in app: String?) -> String {
        let place = app.map { " in \($0)" } ?? ""
        return switch command {
        case .click(let label): "Click “\(label.isEmpty ? "an unlabeled button" : label)”\(place)"
        case .press(let combo):
            "Press \((combo.modifiers.map(\.rawValue).sorted() + [combo.key]).joined(separator: " + "))\(place)"
        case .type(let text): "Type “\(text)”\(place)"
        case .openApp(let name): "Open \(name)"
        case .quitApp(let name): "Quit \(name)"
        case .openURL(let url): "Go to \(url)"
        case .searchWeb(let query): "Search for \(query)"
        case .scroll(let direction, _): "Scroll \(direction.rawValue)"
        case .placeWindow: "Move the window"
        case .volume: "Change the volume"
        case .media: "Change what's playing"
        case .openResult(let number): "Open result \(number)"
        case .showNumbers: "Show numbers"
        case .stop: "Stop"
        case .undoLast: "Take that back"
        case .closeLast: "Close it"
        case .closeOpened: "Closed them"
        case .mac: "Done"
        case .closeSite(let name): "Closed \(name.capitalized)"
        case .clickNumber(let number, _): "Click \(number)"
        case .fill(_, let text): "Fill in “\(text)”\(place)"
        case .choose(_, let text): "Choose “\(text)”\(place)"
        case .clickAt(_, _, let what): "Click \(what.isEmpty ? "an unnamed spot" : what)\(place)"
        case .drag(_, _, let what): "Move \(what)\(place)"
        case .wait: "Wait"
        }
    }
}
