import AppKit
import AVFoundation
import NimbleCore
import WebKit
import SwiftUI

// Testing tools are left out of the app customers get. Otherwise any program could borrow Nimble's permissions.
#if NIMBLE_TOOLS

#if NIMBLE_PREVIEW
if CommandLine.arguments.contains("--flow") {
    try await FlowCheck.run(vault: Vault(service: "local.nimble.flowcheck"))
    exit(0)
}
if CommandLine.arguments.contains("--sign-in-preview") {
    try await FlowCheck.signInPreview()
    exit(0)
}
#endif

// Saves or opens a pretend sign-in, to prove that differently signed copies can share it. Usage: --vault save|open
if let flag = CommandLine.arguments.firstIndex(of: "--vault"), CommandLine.arguments.count > flag + 1 {
    let vault = Vault(service: "local.nimble.vaultcheck")
    if CommandLine.arguments[flag + 1] == "save" { try vault.save(Data("pretend".utf8), as: .session) }
    let clock = ContinuousClock(), time = try clock.measure { print("opened:", try vault.text(.session) ?? "nothing") }
    print("took:", time)
    exit(0)
}

// Read-only speed check: prints counts and timings, never on-screen text.
if CommandLine.arguments.contains("--bench") {
    let clock = ContinuousClock()
    var catalog = AppCatalog(urls: [:])
    print("app scan:", clock.measure { catalog = .scan() }, "apps:", catalog.names.count)
    print("accessibility allowed:", AXIsProcessTrusted())
    if AXIsProcessTrusted(), let app = NSWorkspace.shared.frontmostApplication {
        for _ in 0..<3 {
            var count = 0
            let time = await clock.measure { count = await ScreenReader.snapshot(of: app).controls.count }
            print("screen read:", time, "controls:", count)
        }
    }
}

// Runs a real request in Chrome, only while the page title contains the given word. Risky steps are refused.
// Usage: --do <title word> <model> <request>
if let flag = CommandLine.arguments.firstIndex(of: "--do"), CommandLine.arguments.count > flag + 3 {
    _ = NSApplication.shared // Window pictures need the graphics system running.
    let args = CommandLine.arguments, word = args[flag + 1].lowercased()
    let executor = Executor(catalog: .scan()), brain = Brain(hub: AIHub())
    let clock = ContinuousClock(), start = clock.now
    print("picture access:", WindowCamera.isAllowed)
    let agent = Agent(executor: executor, brain: brain, perform: { command in
        var title: CFTypeRef?
        guard let app = NSWorkspace.shared.frontmostApplication, app.bundleIdentifier == "com.google.Chrome",
              let window = ScreenReader.window(of: app),
              AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) == .success,
              (title as? String)?.lowercased().contains(word) == true else { print("STOPPED: another page is in front"); exit(1) }
        let action = try await executor.prepare(command, isFromAI: true)
        print(" ", clock.now - start, action.summary, action.needsConfirmation ? "[WOULD ASK FIRST]" : "")
        if action.needsConfirmation {
            guard args.contains("--approve"), word == "lantern" else { throw Agent.Declined() } // Practice page only.
        }
        try await executor.run(action)
    }, report: { print(clock.now - start, "says:", $0, $2 ? "NEEDS YOU:" : "|", $1) })
    if let later = args.firstIndex(of: "--later"), args.count > later + 1 {
        _ = Task { try await Task.sleep(for: .seconds(4)); print("  (person adds: \(args[later + 1]))"); agent.add(args[later + 1]) }
    }
    do { _ = try await agent.run(args[flag + 3]); print("FINISHED in", clock.now - start) } catch { print("FAILED:", error, clock.now - start) }
    await brain.reset()
    exit(0)
}

// Asks the Claude app on this Mac about a made-up screen. Usage: --claude <model>
if let flag = CommandLine.arguments.firstIndex(of: "--claude"), CommandLine.arguments.count > flag + 1 {
    let model = CommandLine.arguments[flag + 1], claude = ClaudeCode(), clock = ContinuousClock()
    await claude.warmUp(model: model, instructions: Brain.instructions)
    try await Task.sleep(for: .seconds(3))
    var memory = AIMemory()
    for request in ["New request: search for quiet hotels", "New request: open the cheapest hotel"] {
        let controls = [ScreenText.Control(role: "AXTextField", label: "Search"), .init(role: "AXLink", label: "Hotel Uno 140 euros"), .init(role: "AXLink", label: "Hotel Due 90 euros")]
        let screen = ScreenText.describe(app: "Chrome", today: "Monday 28 December 2026", controls: controls, texts: ["Hotels in Rome"])
        let start = clock.now
        let answer = try await claude.ask(memory.asking(request, screen: screen, picture: nil), model: model, instructions: Brain.instructions)
        memory = memory.adding(request, answer: answer.text)
        print(clock.now - start, "tokens:", answer.tokens, try AIPlan.decode(answer.text).commands)
        try await Task.sleep(for: .seconds(2))
    }
    await claude.stop()
    exit(0)
}

// Runs requests that need no AI and times them until the page is ready. Closes only the tab it opened. Usage: --quick <phrases...>
if let flag = CommandLine.arguments.firstIndex(of: "--quick") {
    _ = NSApplication.shared
    let catalog = AppCatalog.scan(), parser = CommandParser(appNames: catalog.names), executor = Executor(catalog: catalog), clock = ContinuousClock()
    let agent = Agent(executor: executor, brain: Brain(hub: AIHub()), perform: { _ in }, report: { _, _, _ in })
    for phrase in CommandLine.arguments[(flag + 1)...] {
        let commands: [Command]
        switch parser.parse(phrase) {
        case .local(let found), .headStart(let found, _), .localThenAsk(let found, _): commands = found
        default: print("NEEDS AI:", phrase); continue
        }
        let before = await agent.describeScreen(), start = clock.now
        do { for command in commands { try await executor.run(try await executor.prepare(command, isFromAI: false)) } }
        catch { print(phrase, "| FAILED:", (error as? ActionError)?.message ?? "\(error)", clock.now - start, NSWorkspace.shared.frontmostApplication.flatMap(ScreenReader.pageAddress)?.path() ?? ""); continue }
        let done = clock.now - start
        _ = try await agent.settledScreen(after: before, opensPage: true)
        print(phrase, "| done:", done, "| page ready:", clock.now - start, "| controls:", executor.numbered.count,
              NSWorkspace.shared.frontmostApplication.flatMap(ScreenReader.pageAddress)?.host() ?? "no page")
    }
    if executor.isOnOwnTab { _ = InputSender.press(KeyCombo("w", [.command])) }
    exit(0)
}

// How soon Nimble starts on a task. Changes nothing on the screen. Usage: --starts <folder with recordings> <rounds>
if let flag = CommandLine.arguments.firstIndex(of: "--starts"), CommandLine.arguments.count > flag + 2 {
    let args = CommandLine.arguments
    try await SpeedCheck.starts(folder: URL(fileURLWithPath: args[flag + 1]), rounds: Int(args[flag + 2]) ?? 9)
    exit(0)
}

// Tries "undo that" for real. Needs a TextEdit window. Usage: --try-undo
if CommandLine.arguments.contains("--try-undo") {
    _ = NSApplication.shared
    try await SpeedCheck.tryUndo()
    exit(0)
}

// The speed numbers on the website. Usage: --speed <folder with recordings> <rounds> [task]
if let flag = CommandLine.arguments.firstIndex(of: "--speed"), CommandLine.arguments.count > flag + 2 {
    _ = NSApplication.shared
    let args = CommandLine.arguments
    try await SpeedCheck.run(folder: URL(fileURLWithPath: args[flag + 1]), rounds: Int(args[flag + 2]) ?? 10, only: args.count > flag + 3 ? args[flag + 3] : nil)
    exit(0)
}

// Opens a page and prints when its address, loading state and links change. Closes only the tab it opened. Usage: --trace <address>
if let flag = CommandLine.arguments.firstIndex(of: "--trace"), CommandLine.arguments.count > flag + 1 {
    _ = NSApplication.shared
    let work = WorkTab(), clock = ContinuousClock(), url = URL(string: CommandLine.arguments[flag + 1])!, start = clock.now
    try await work.open(url)
    print("opened", clock.now - start)
    var last = ""
    while clock.now - start < .seconds(8), let app = NSWorkspace.shared.frontmostApplication {
        let page = ScreenReader.pageAddress(of: app), before = clock.now
        let links = await ScreenReader.snapshot(of: app).controls.filter { $0.role == "AXLink" }, read = clock.now - before
        let addresses = links.map { ScreenReader.address(of: $0.ref) }
        let line = "\(page?.path() ?? "-") matches:\(page.map { ResultLinks.isShowing(url, on: $0) } ?? false) loading:\(ScreenReader.isLoading(app)) links:\(links.count) first:\(page.flatMap { ResultLinks.position(of: 1, among: addresses, on: $0) } ?? -1)"
        if line != last { print(clock.now - start, "read took", read, line, addresses.compactMap { $0?.path().prefix(28) }.suffix(3)); last = line }
        try await Task.sleep(for: .milliseconds(40))
    }
    if work.isInFront { _ = InputSender.press(KeyCombo("w", [.command])) }
    exit(0)
}

// Compares asking Claude after the pause with asking during it, on a made-up screen. Nothing is clicked. Usage: --ahead
if CommandLine.arguments.contains("--ahead") {
    let claude = ClaudeCode(), clock = ContinuousClock(), pause = Duration.milliseconds(600)
    let controls = (1...90).map { ScreenText.Control(role: "AXLink", label: "Example article number \($0)") }
    let screen = ScreenText.describe(app: "Safari", today: "Wednesday 30 December 2026", controls: controls, texts: ["Example news"])
    for round in 1...3 {
        let turns = AIMemory().asking("New request: open article number \(round * 7)", screen: screen, picture: nil)
        for isAhead in [false, true] {
            await claude.warmUp(model: "sonnet", instructions: Brain.instructions)
            try await Task.sleep(for: .seconds(2))
            let start = clock.now
            async let answer = {
                if !isAhead { try await Task.sleep(for: pause) }
                return try await claude.ask(turns, model: "sonnet", instructions: Brain.instructions)
            }()
            try await Task.sleep(for: pause)
            print(isAhead ? "early:" : "after:", try await AIPlan.decode(answer.text).commands, clock.now - start)
        }
    }
    await claude.stop()
    exit(0)
}

// Counts sound arriving from the microphone, then breaks it to see it recover. Nothing is saved, and it never asks for access.
if CommandLine.arguments.contains("--microphone") {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { print("no microphone access here"); exit(2) }
    let voice = VoiceListener()
    voice.onProblem = { print("problem:", $0) }
    for round in 1...2 {
        try await voice.start(hints: [])
        try await Task.sleep(for: .seconds(1))
        let before = voice.buffersHeard
        voice.breakMicrophone()
        try await Task.sleep(for: .milliseconds(300))
        let broken = voice.buffersHeard
        try await Task.sleep(for: .seconds(4))
        print("round \(round): heard \(before), stopped at \(broken), after recovering \(voice.buffersHeard)")
        voice.stop()
    }
    exit(0)
}

// Usage: --tabs [address] [part of a link]. Opens pages the way requests do and counts tabs. Closes only the tab it opened.
if CommandLine.arguments.contains("--tabs") {
    _ = NSApplication.shared
    let work = WorkTab(), clock = ContinuousClock()
    let given = Array(CommandLine.arguments.drop { $0 != "--tabs" }.dropFirst()), wanted = given.dropFirst().first ?? ""
    func report(_ step: String, _ time: Duration) async throws {
        try await Task.sleep(for: .milliseconds(1200))
        guard let app = NSWorkspace.shared.frontmostApplication else { return }
        print(step, time, "tabs:", ScreenReader.tabs(of: app).count, "in Nimble's tab:", work.isInFront, ScreenReader.pageAddress(of: app)?.host() ?? "no page")
    }
    for address in ["https://example.com/", "https://example.org/", given.first ?? "https://example.net/?q=a%20b"] {
        let time = try await clock.measure { try await work.open(URL(string: address)!) }
        try await report(address, time)
    }
    if !wanted.isEmpty { try await Task.sleep(for: .seconds(5)) } // Real sites load slowly.
    if let app = NSWorkspace.shared.frontmostApplication,
       let url = await ScreenReader.snapshot(of: app).controls.lazy.compactMap({ work.destination(of: $0) })
           .first(where: { wanted.isEmpty || $0.absoluteString.contains(wanted) }) {
        let time = try await clock.measure { try await work.navigate(to: url) }
        try await report("link", time)
    } else { print("no link to follow") }
    if work.isInFront { _ = InputSender.press(KeyCombo("w", [.command])) }
    try await Task.sleep(for: .milliseconds(600))
    if let app = NSWorkspace.shared.frontmostApplication { print("after closing it, tabs:", ScreenReader.tabs(of: app).count) }
    exit(0)
}

// Usage: --hearing <recordings...>
if let flag = CommandLine.arguments.firstIndex(of: "--hearing") {
    let apps = AppCatalog.scan().names
    for path in CommandLine.arguments[(flag + 1)...] {
        let url = URL(fileURLWithPath: path)
        print("##", url.deletingPathExtension().lastPathComponent)
        for (name, isFast, hints) in [("fast+apps", true, apps), ("fast", true, []), ("accurate+apps", false, apps), ("accurate", false, [])] {
            let result = try await HearingComparison.transcribe(url, isFast: isFast, hints: hints)
            print("  \(name):", result.text, result.took)
        }
    }
    exit(0)
}

// Rehearses the practice booking through the real controller, with phrases as if spoken.
if CommandLine.arguments.contains("--rehearse") {
    _ = NSApplication.shared
    var title: CFTypeRef?
    if let app = NSWorkspace.shared.frontmostApplication, let window = ScreenReader.window(of: app) {
        AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title)
    }
    guard (title as? String)?.hasPrefix("Lantern Quay") == true else { print("practice page isn't in front"); exit(1) }
    let controller = Controller(catalog: .scan(), hub: AIHub()), clock = ContinuousClock(), start = clock.now
    var last = "", questions = 0, hasAdded = false
    controller.handlePhrase("book the room from March 9th to 11th")
    while clock.now - start < .seconds(60) {
        let line = "\(controller.mode) | \(controller.status) | \(controller.why)"
        if line != last { print(clock.now - start, line); last = line }
        if !hasAdded, clock.now - start > .seconds(3) {
            hasAdded = true
            controller.handlePhrase("for 3 adults and 2 children, the kids are 7 and 10")
        } else if controller.mode == .confirming {
            questions += 1
            print("  QUESTION:", controller.pending?.summary ?? "", "|", controller.facts)
            controller.handlePhrase("yeah")
        } else if controller.mode == .off { break }
        try await Task.sleep(for: .milliseconds(50))
    }
    print("questions asked:", questions, "ended in:", controller.mode)
    controller.stop()
    exit(0)
}

// Usage: --listen <seconds> [off]. Hears through the real microphone, runs nothing. "off" leaves the Mac's own sound in.
if let flag = CommandLine.arguments.firstIndex(of: "--listen"), CommandLine.arguments.count > flag + 1 {
    let before = Preferences.shared.ignoresOwnSound
    Preferences.shared.ignoresOwnSound = !CommandLine.arguments.contains("off")
    if let voice = CommandLine.arguments.firstIndex(of: "--voice"), CommandLine.arguments.count > voice + 2 {
        try PretendVoice.load(URL(fileURLWithPath: CommandLine.arguments[voice + 1]), after: 1, loudness: Float(CommandLine.arguments[voice + 2]) ?? 0.1)
    }
    print(await VoiceDiagnostics.listen(for: .seconds(Double(CommandLine.arguments[flag + 1]) ?? 10)))
    Preferences.shared.ignoresOwnSound = before
    try await Task.sleep(for: .milliseconds(300)) // Lets the sound connection close.
    exit(0)
}

// Usage: --voicetest <recording> <report file>. Must run from Nimble.app so it has permission.
// Listens, lets macOS's speech helper disappear as it does after a while, and listens again.
if let flag = CommandLine.arguments.firstIndex(of: "--helper-gone"), CommandLine.arguments.count > flag + 1 {
    let audio = URL(fileURLWithPath: CommandLine.arguments[flag + 1])
    await VoiceDiagnostics.rememberHelpers()
    await SpeechFiles.warmUp()
    try await Task.sleep(for: .seconds(1))
    for round in 1...4 {
        print("round \(round)\n" + (await VoiceDiagnostics.report(audio: audio)))
        print("  old check: \(await VoiceDiagnostics.oldCheck())")
        if round < 4 { await VoiceDiagnostics.stopOwnHelper() }
    }
    exit(0)
}
if let flag = CommandLine.arguments.firstIndex(of: "--voicetest"), CommandLine.arguments.count > flag + 2 {
    let paths = CommandLine.arguments[(flag + 1)...].prefix(2).map { URL(fileURLWithPath: $0) }
    try await VoiceDiagnostics.report(audio: paths[0]).write(to: paths[1], atomically: true, encoding: .utf8)
    exit(0)
}

// Read-only: what Nimble sees in Chrome, only when the current page title contains the given word.
if let flag = CommandLine.arguments.firstIndex(of: "--page"), CommandLine.arguments.count > flag + 1,
   let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.google.Chrome").first {
    let clock = ContinuousClock(), word = CommandLine.arguments[flag + 1].lowercased()
    var title: CFTypeRef?
    if let window = ScreenReader.window(of: app) { AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title) }
    guard (title as? String)?.lowercased().contains(word) == true else { print("that page isn't in front"); exit(0) }
    for round in 1...2 {
        var screen = ScreenSnapshot()
        let time = await clock.measure { screen = await ScreenReader.snapshot(of: app) }
        print("read \(round):", time, "controls:", screen.controls.count, "texts:", screen.texts.count)
        if round == 2 {
            for (index, item) in screen.controls.enumerated() {
                print(index + 1, item.role, Int(item.frame.width), "x", Int(item.frame.height), item.label.prefix(40))
            }
        }
    }
    exit(0)
}

// Real end-to-end check using Calculator only. Skips if the person already has it open.
if CommandLine.arguments.contains("--selftest") {
    let isOpen = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator").isEmpty
    guard AXIsProcessTrusted(), !isOpen else { print("SKIPPED: Calculator is open or access is off"); exit(0) }
    let catalog = AppCatalog.scan()
    let parser = CommandParser(appNames: catalog.names), executor = Executor(catalog: catalog)
    let clock = ContinuousClock()
    for phrase in ["open calculator", "click 7", "click seven button", "move window to the left", "quit calculator"] {
        if phrase != "open calculator",
           NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.calculator" {
            print("STOPPED: Calculator is no longer in front"); break
        }
        let start = clock.now
        do {
            guard case .local(let commands) = parser.parse(phrase) else { print("NOT LOCAL:", phrase); continue }
            var pressed = ""
            for command in commands {
                let action = try await executor.prepare(command, isFromAI: false)
                try await executor.run(action)
                pressed = action.target?.label ?? ""
            }
            let isWrong = phrase.hasPrefix("click") && pressed != "7"
            print(isWrong ? "FAIL" : "ok  ", phrase, clock.now - start, pressed.isEmpty ? "" : "pressed: \(pressed)")
        } catch { print("FAIL", phrase, clock.now - start, error.localizedDescription) }
        try await Task.sleep(for: .milliseconds(1100))
        if phrase == "open calculator" {
            print("     labels:", await executor.readScreen().prefix(8).map(\.label))
        }
        if phrase.hasPrefix("move"), let app = NSWorkspace.shared.frontmostApplication {
            print("     window:", ScreenReader.window(of: app).flatMap(ScreenReader.frame) ?? .zero)
        }
    }
    let left = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.calculator")
    print("calculator closed:", left.isEmpty)
    left.forEach { $0.terminate() }
}

// Usage: --screens <folder>. Pictures of every setup page. Run it from inside an app copy, so the typeface is there.
if let flag = CommandLine.arguments.firstIndex(of: "--screens"), CommandLine.arguments.count > flag + 1 {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    // The app has to be running, or its web views never start.
    Task { @MainActor in
    do {
    let folder = URL(fileURLWithPath: CommandLine.arguments[flag + 1]), hub = AIHub()
    let model = AppModel(hub: hub, account: AccountService()), controller = Controller(catalog: .scan(), hub: hub)
    let pages: [(String, AppModel.Page)] = [("1-welcome", .welcome), ("2-goal", .goal), ("2b-source", .source), ("2c-work", .work), ("2d-text", .textSize), ("3-microphone", .permission(.microphone)), ("4-practice", .practice),
                                            ("5c-signup", .signUp), ("6-control", .permission(.control)), ("7-pictures", .permission(.pictures)),
                                            ("7b-startup", .startUp), ("7c-review", .review), ("7d-leave", .leave), ("8-plan", .plan), ("9-connect", .connect), ("10-ready", .ready), ("12-settings", .settings)]
    let host = NSHostingView(rootView: MainView(model: model, controller: controller))
    let window = NSWindow(contentRect: .init(x: -4000, y: 0, width: 900, height: 720), styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = host
    window.appearance = NSAppearance(named: .aqua)
    for (name, page) in pages {
        model.go(to: page)
        try await Task.sleep(for: .milliseconds(1100))
        host.layoutSubtreeIfNeeded()
        guard let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
        host.cacheDisplay(in: host.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png"))
    }
    model.go(to: .settings)
    let more: [(String, AppModel.Tab, Bool)] = [("12b-ideas", .ideas, false), ("12c-ai", .ai, false), ("12d-voice", .voice, false), ("12e-privacy", .privacy, false), ("12f-plan", .plan, false), ("12g-menu", .home, true)]
    for (name, tab, isOpen) in more {
        model.show(tab)
        model.isMenuOpen = isOpen
        try await Task.sleep(for: .milliseconds(1100))
        guard let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
        host.cacheDisplay(in: host.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png"))
    }
    // Pictures of the window leave out web views, so the glass is added from what the web view itself shows.
    window.setFrameOrigin(.init(x: 60, y: 60)) // Web views only draw while they are on the screen.
    window.orderFrontRegardless()
    func webView(in view: NSView) -> WKWebView? { view as? WKWebView ?? view.subviews.lazy.compactMap { webView(in: $0) }.first }
    for (name, page) in [("13-welcome-glass", AppModel.Page.welcome)] {
        model.isMenuOpen = false
        model.go(to: page)
        try await Task.sleep(for: .seconds(4))
        guard let glass = webView(in: host), let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { print(name, "has no glass"); continue }
        host.cacheDisplay(in: host.bounds, to: picture)
        // What the web view shows, with everything darker in the window (the words and buttons) laid over it.
        let shown = try await glass.takeSnapshot(configuration: nil), size = CGSize(width: picture.pixelsWide, height: picture.pixelsHigh), area = CGRect(origin: .zero, size: size)
        guard let below = shown.cgImage(forProposedRect: nil, context: nil, hints: nil), let above = picture.cgImage,
              let canvas = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { continue }
        canvas.draw(below, in: area)
        canvas.setBlendMode(.darken)
        canvas.draw(above, in: area)
        if let image = canvas.makeImage() { try NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: folder.appending(path: "\(name).png")) }
    }
    model.pretendUpdate("1.2")
    try await Task.sleep(for: .milliseconds(1100))
    if let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "11-update.png"))
    }
    model.pretendUpdate("1.8", isEarly: true)
    try await Task.sleep(for: .milliseconds(1100))
    if let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds) {
        host.cacheDisplay(in: host.bounds, to: picture)
        try picture.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "11b-early.png"))
    }
    exit(0)
    } catch { print("Pictures failed:", error); exit(1) }
    }
    app.run()
}

// Usage: --try-update. Really updates the app copy it runs from, using the website built into that copy.
if CommandLine.arguments.contains("--try-update") {
    let setup = AppSetup.current
    do {
        try await Updater.install(setup.site.appending(path: "download/Nimble.dmg"), newerThan: setup.version)
        print("UPDATED from", setup.version)
    } catch { print("REFUSED:", error.localizedDescription) }
    print("accessibility:", AXIsProcessTrusted())
    exit(0)
}

// Opens and closes a pretend bar in the notch, so its motion can be filmed. It does nothing else.
if CommandLine.arguments.contains("--motion") {
    MainActor.assumeIsolated { NotchMotion.run() }
    exit(0)
}

if let flag = CommandLine.arguments.firstIndex(of: "--art"), CommandLine.arguments.count > flag + 1 {
    try ArtExport.write(to: URL(fileURLWithPath: CommandLine.arguments[flag + 1]))
    exit(0)
}

if !CommandLine.arguments.contains(where: { ["--bench", "--selftest"].contains($0) }) { MainActor.assumeIsolated { startApp() } }
#else
MainActor.assumeIsolated { startApp() }
#endif

@MainActor func startApp() {
    let delegate = AppDelegate()
    NSApplication.shared.delegate = delegate
    NSApplication.shared.setActivationPolicy(.regular)
    withExtendedLifetime(delegate) { NSApplication.shared.run() }
}
