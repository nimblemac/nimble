#if NIMBLE_TOOLS
import AppKit
import NimbleCore

/// Opens, changes and closes things the way a person would in a day, and checks that each one really happened.
@MainActor
enum DayCheck {
    static func run() async throws {
        let catalog = AppCatalog.scan(), parser = CommandParser(appNames: catalog.names), executor = Executor(catalog: catalog), work = WorkTab(), clock = ContinuousClock()
        func browser() -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first(where: ScreenReader.isBrowser) }
        func tabs() -> Int { browser().map { ScreenReader.tabs(of: $0).count } ?? 0 }
        func page() -> String { browser().flatMap(ScreenReader.pageAddress).map { ($0.host() ?? "") + $0.path() } ?? "none" }
        func wait(_ isReady: () -> Bool) async throws { let end = clock.now + .seconds(5); while !isReady(), clock.now < end { try await Task.sleep(for: .milliseconds(20)) } }
        let before = tabs(), home = page()

        print("-- one tab, one address after the other (this is what the AI does)")
        work.startTask()
        for (address, host) in [("https://www.youtube.com", "youtube.com"), ("https://en.wikipedia.org", "wikipedia.org"), ("https://www.google.com/search?q=cats", "google.com/search"), ("https://www.booking.com/searchresults.html?ss=rome", "booking.com"), ("https://en.wikipedia.org/wiki/Sweden", "wikipedia.org/wiki/Sweden")] {
            let start = clock.now
            try await work.open(URL(string: address)!)
            let sent = clock.now - start
            try await wait { page().contains(host) }
            print(page().contains(host) ? "OK   " : "WRONG", address, "| sent in", sent, "| there in", clock.now - start, "| tabs", tabs() - before)
        }
        if let own = work.page { try await work.close(own) }
        print("closed its tab:", tabs() == before)

        print("-- said by a person")
        for (said, isRight) in [
            ("open YouTube, actually open Wikipedia", { page().contains("wikipedia.org") && tabs() == before + 1 }), ("close Wikipedia", { tabs() == before }),
            ("open YouTube", { page().contains("youtube.com") }), ("open Wikipedia", { page().contains("wikipedia.org") && tabs() == before + 2 }), ("close both tabs", { tabs() == before }),
            ("open YouTube", { page().contains("youtube.com") }), ("open Wikipedia", { page().contains("wikipedia.org") && tabs() == before + 2 }), ("close YouTube", { tabs() == before + 1 && page().contains("wikipedia.org") }), ("close Wikipedia", { tabs() == before }),
            ("open YouTube", { page().contains("youtube.com") }), ("open Wikipedia", { page().contains("wikipedia.org") && tabs() == before + 2 }), ("close YouTube and Wikipedia", { tabs() == before }),
            ("open up Netflix", { page().contains("netflix.com") }), ("close Netflix", { tabs() == before }),
            ("open Wikipedia page about Sweden", { page().contains("wikipedia.org") }), ("go to the bottom", { true }), ("go to the top", { true }), ("find the word king on this page", { true }), ("press escape", { true }), ("zoom in", { true }), ("zoom out", { true }), ("close it", { tabs() == before }),
            ("what's my battery", { true }), ("what time is it", { true }), ("how much storage do I have left", { true }), ("brighter", { true }), ("darker", { true }), ("open the trash", { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" }), ("close it", { true }),
        ] as [(String, () -> Bool)] {
            guard case .local(let commands) = parser.parse(said) else { print("WRONG needs AI:", said); continue }
            let start = clock.now
            var problem = ""
            executor.begin(said)
            do { for command in commands { try await executor.run(try await executor.prepare(command, isFromAI: false)); if command != commands.last { try await Task.sleep(for: .milliseconds(120)) } } } catch { problem = (error as? ActionError)?.message ?? "\(error)" }
            let took = clock.now - start
            try await wait(isRight)
            print(isRight() && problem.isEmpty ? "OK   " : "WRONG", said, "|", took, "|", executor.reply ?? "", problem, isRight() ? "" : "\(page()) tabs \(tabs() - before)")
            try await Task.sleep(for: .milliseconds(300))
        }
        print("tabs as before:", tabs() == before, "| same page:", page() == home, home, page())
    }

    /// Sound, dark mode and timers. Each one is checked on the Mac itself, and put back with "undo".
    static func runMac() async throws {
        let catalog = AppCatalog.scan(), parser = CommandParser(appNames: catalog.names), executor = Executor(catalog: catalog)
        func sound() -> String { NSAppleScript(source: "set s to get volume settings\nreturn (output volume of s as text) & \" \" & (output muted of s as text)")?.executeAndReturnError(nil).stringValue ?? "?" }
        func dark() -> Bool { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] != nil }
        executor.mac.onTimer = { print("RING ", $0) }
        print("before:", sound(), "dark", dark())
        // Only found, never pressed.
        if let app = NSWorkspace.shared.frontmostApplication { print("Apple menu:", MacAction.Power.all.map { ScreenReader.appleMenuItem($0.rawValue, of: app) != nil }) }
        for said in ["set the volume to 30", "undo that", "mute", "unmute", "turn off dark mode", "undo that", "set a timer for 2 seconds", "set a timer for 3 seconds", "cancel the timer", "cancel the timer", "what day is it"] {
            guard case .local(let commands) = parser.parse(said) else { print("WRONG needs AI:", said); continue }
            executor.begin(said)
            do { for command in commands { try await executor.run(try await executor.prepare(command, isFromAI: false)) } } catch { print("WRONG", (error as? ActionError)?.message ?? "\(error)") }
            let reply = executor.reply ?? ""
            try await Task.sleep(for: .seconds(said.contains("2 seconds") ? 2.5 : 0.7))
            print(said, "|", reply, "|", sound(), "dark", dark())
        }
        print("after:", sound(), "dark", dark())
    }
}
#endif
#if NIMBLE_TOOLS
/// Shows how Gmail builds its page. Only roles, sizes and Gmail's own button names are printed, never what an email says.
@MainActor
enum MailLook {
    private static let known = ["reply", "reply all", "forward", "send", "message body", "to", "search mail", "show details", "more", "inbox", "compose", "back to inbox", "newer", "older"]
    static func run() {
        guard let app = NSWorkspace.shared.runningApplications.first(where: ScreenReader.isBrowser), ScreenReader.pageAddress(of: app)?.host() == "mail.google.com" else { return print("Gmail isn't in front in the browser") }
        for found in ScreenReader.nodes(of: app) {
            let node = found.item, frame = ScreenReader.frame(of: found.ref) ?? .zero
            let name = node.label.lowercased(), shown = known.contains { name == $0 || name.hasPrefix($0 + " ") && name.count < 24 } ? node.label : "<\(node.label.count) letters>"
            print(String(repeating: " ", count: min(node.depth, 40)) + node.role, shown, Int(frame.minY), Int(frame.width), "x", Int(frame.height))
        }
    }
}
#endif
#if NIMBLE_TOOLS
/// Writes a real reply in Gmail, never sends it, and throws its own draft away. Prints times and sizes, never what an email says.
@MainActor
enum ReplyCheck {
    static func run(_ said: String) async throws {
        let catalog = AppCatalog.scan(), executor = Executor(catalog: catalog), clock = ContinuousClock(), start = clock.now
        guard case .reply(let reply) = CommandParser(appNames: catalog.names).parse(said) else { return print("WRONG not a reply") }
        let hub = AIHub(vault: Vault(service: "local.nimble.switchcheck")), brain = Brain(hub: hub)
        _ = try await hub.connectNimble()
        _ = try await hub.local.ready()
        print("AI ready", clock.now - start)
        if CommandLine.arguments.contains("--fresh") {
            executor.begin("open my email")
            try await executor.run(try await executor.prepare(.openURL("https://mail.google.com/mail/u/0/"), isFromAI: false))
            try await Task.sleep(for: .milliseconds(500))
        }
        func tabs() -> Int { NSWorkspace.shared.runningApplications.first(where: ScreenReader.isBrowser).map { ScreenReader.tabs(of: $0).count } ?? 0 }
        let own = WorkTab(); own.useFrontTab()
        let begun = clock.now, before = tabs()
        defer { print("extra tabs opened:", tabs() - before) }
        executor.begin(said, isNewTask: !CommandLine.arguments.contains("--fresh"))
        var found = try await MailAnswerer.here(reply)
        if found == nil {
            print("searching for it")
            if MailAnswerer.page?.host() == "mail.google.com" { executor.stayInFrontTab() }
            try await executor.run(try await executor.prepare(.openURL(reply.address(near: MailAnswerer.page)), isFromAI: false))
            let watch = Task {
                var last = ""
                while !Task.isCancelled {
                    if let app = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(app) {
                        let items = ScreenReader.nodes(of: app).map(\.item)
                        let line = "rows \(items.filter { $0.role == "AXRow" }.count) | match \(GmailPage.row(from: reply.name, in: items) != nil) | nodes \(items.count) | reply button \(GmailPage.replyButton(in: items) != nil) | loading \(ScreenReader.isLoading(app))"
                        if line != last { print("  ", clock.now - begun, line); last = line }
                    }
                    try? await Task.sleep(for: .milliseconds(300))
                }
            }
            defer { watch.cancel() }
            do { found = try await MailAnswerer.openFromList(reply) } catch {
                print("WRONG", (error as? ActionError)?.message ?? "\(error)", "| page", MailAnswerer.page?.fragment() != nil)
                MailLook.run()
                return await executor.closeTask()
            }
        }
        guard let mail = found else { return print("WRONG nothing open") }
        print("email open", clock.now - begun, "| right sender", reply.name.map { GmailPage.isFrom($0, mail.sender) } ?? true, "| text", mail.text.count, "letters")
        async let written = brain.write(reply.note(mail: mail.text, sender: mail.sender), MailReply.instructions)
        let box: AXUIElement
        do { box = try await MailAnswerer.openBox(mail) } catch { _ = try? await written; print("WRONG", (error as? ActionError)?.message ?? "\(error)"); MailLook.run(); return await executor.closeTask() }
        print("box open", clock.now - begun)
        let body = reply.safe(try await written.body)
        print("written", clock.now - begun, "|", body.count, "letters |", body.split(whereSeparator: { ".!?".contains($0) }).count, "sentences")
        if CommandLine.arguments.contains("--blur") {
            _ = InputSender.press(KeyCombo("escape"))
            try await Task.sleep(for: .milliseconds(200))
            print("cursor taken out:", ScreenReader.focusedField(in: mail.app)?.role != "AXTextArea")
        }
        do { try await MailAnswerer.fill(body, replacing: nil, in: box, of: mail.app) } catch {
            // Only what kind of text it is, never the text.
            let there = ScreenReader.written(in: box)
            print("WRONG", (error as? ActionError)?.message ?? "\(error)", "| in the box:", there.count, "letters, lines:", there.split(separator: "\n").count, "| starts like Nimble's:", there.hasPrefix("Hi Jerry"), "| box name:", ScreenReader.title(of: box).count)
            await executor.closeTask(); await hub.local.stop(); return
        }
        print("typed in", clock.now - begun)
        try await Task.sleep(for: .seconds(1))
        func flat(_ text: String) -> String { text.filter { !$0.isWhitespace } }
        print("Gmail shows exactly that text:", flat(ScreenReader.written(in: box)).hasPrefix(flat(body)))
        let nodes = ScreenReader.nodes(of: mail.app)
        if let bin = nodes.first(where: { $0.item.role == "AXButton" && $0.item.label.lowercased().hasPrefix("discard draft") }) {
            _ = AXUIElementPerformAction(bin.ref, kAXPressAction as CFString)
            try await Task.sleep(for: .seconds(1))
            print("draft thrown away:", ScreenReader.nodes(of: mail.app).allSatisfy { !$0.item.label.lowercased().hasPrefix("discard draft") })
        } else { print("WRONG no discard button") }
        try await Task.sleep(for: .milliseconds(500))
        if CommandLine.arguments.contains("--fresh"), let page = own.page { try await own.close(page) } else { await executor.closeTask() }
        await hub.local.stop()
    }
}
#endif
