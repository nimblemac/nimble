import AppKit
import NimbleCore

struct ActionError: LocalizedError {
    let message: String
    /// Nimble couldn't work out what was meant by itself, so the AI may try.
    var isUnclear = false
    var errorDescription: String? { message }
}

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

    /// The person's own words for this request, so the safety check knows what they asked for.
    private(set) var request = ""
    private static let shortReply = 4

    /// A short reply such as "continue" or "yes, that one" still belongs to the request before it.
    func begin(_ words: String) {
        pressed = []
        stepsBefore = steps
        steps = []
        request = words.split(separator: " ").count <= Self.shortReply ? "\(request) \(words)" : words
    }

    func add(_ words: String) { request += " \(words)" }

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
        let target = try await findTarget(command, isFromAI: isFromAI)
        try refusePrivate(command, target, field, isFromAI: isFromAI)
        if isFromAI { try refuseWrongKind(command, target) }
        let spot = controlUnder(command)
        let policy = RiskPolicy(frontmostBundleID: app?.bundleIdentifier, isFromAI: isFromAI, isReturnHarmless: isHarmless,
                                asksEveryTime: Preferences.shared.asksEveryTime, control: Self.kind((target ?? spot)?.role), request: request)
        let checks = Self.checks(command, target, spot) + Self.pressedButton(command, field)
        for case .refuse(let reason) in checks.map(policy.verdict) { throw ActionError(message: reason) }
        return PreparedAction(command: command, target: target, app: app,
                              summary: Self.describe(Self.shown(command, target, spot), in: app?.localizedName),
                              needsConfirmation: checks.contains(where: policy.needsConfirmation),
                              mustAskEveryTime: checks.contains(where: policy.mustAskEveryTime))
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
        throw ActionError(message: isFromAI ? "This is a private field, so the person must fill it in. Stop and tell them." : "That's a private field. Type it yourself.")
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
        if action.command == .undoLast { return try await takeBackLast() }
        let step = takeBack(for: action)
        #if NIMBLE_TOOLS
        if let willStart { return willStart() }
        #endif
        try await carryOut(action)
        if !Self.changesNothing(action.command) { steps.append(step) }
    }

    private func carryOut(_ action: PreparedAction) async throws {
        switch (action.command, action.target) {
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
        case .type(let text): InputSender.type(text)
        case .press(let combo):
            guard InputSender.press(combo) else { throw ActionError(message: "I don't know the \(combo.key) key.") }
        case .scroll(let direction, let amount): scroll(direction, amount)
        case .placeWindow(let placement): try place(placement)
        case .volume(let change): try setVolume(change)
        case .media(let change): InputSender.press(change)
        case .showNumbers, .stop, .undoLast, .click, .clickNumber, .fill, .choose, .openResult: break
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

    private func wasPressed(_ target: ScreenElement) -> Bool { pressed.contains { CFEqual($0, target.ref) } }

    private func open(_ name: String) async throws {
        guard let url = catalog.urls.first(where: { $0.key.lowercased() == name.lowercased() })?.value else {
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

    // MARK: Taking back

    typealias TakeBack = () async throws -> Void

    private static func changesNothing(_ command: Command) -> Bool {
        switch command {
        case .showNumbers, .stop, .wait, .scroll, .undoLast: true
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
        case .clickNumber(let number, _): "Click \(number)"
        case .fill(_, let text): "Fill in “\(text)”\(place)"
        case .choose(_, let text): "Choose “\(text)”\(place)"
        case .clickAt(_, _, let what): "Click \(what.isEmpty ? "an unnamed spot" : what)\(place)"
        case .drag(_, _, let what): "Move \(what)\(place)"
        case .wait: "Wait"
        }
    }
}
