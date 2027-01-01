#if NIMBLE_TOOLS
import AppKit
import AVFoundation
import NimbleCore

/// Where the speed numbers on the website come from. It plays a spoken sentence through Nimble's real listener
/// and measures from the last sound until the task is finished on the screen.
/// Usage: --speed <folder with recordings> <rounds> [task]
@MainActor
enum SpeedCheck {
    private struct Job {
        let name: String
        var rounds: Int?
        /// The app the task happens in, brought to the front first.
        var stage: String?
        var prepare: () async throws -> Void = {}
        let isDone: () -> Bool
        var tidy: () async throws -> Void = {}
    }

    private static let timeLimit: Duration = .seconds(15)
    /// Long before the first round, so it never starts while someone is working.
    private static let (quietAtFirst, quietBetween) = (15.0, 2.0)
    private static let longestWait: Duration = .seconds(5400)
    private static let clock = ContinuousClock()

    static func run(folder: URL, rounds: Int, only: String?) async throws {
        setvbuf(stdout, nil, _IOLBF, 0) // Results show as they come.
        let catalog = AppCatalog.scan(), executor = Executor(catalog: catalog), parser = CommandParser(appNames: catalog.names)
        let before = NSWorkspace.shared.frontmostApplication, sound = volume()
        for job in jobs(executor) where only == nil || only == job.name {
            let audio = try AVAudioFile(forReading: folder.appending(path: "\(job.name).wav"))
            var times: [Double] = []
            for round in 0..<(job.rounds ?? rounds) {
                guard await handsAreOff(for: round == 0 ? quietAtFirst : quietBetween) else { print("STOPPED: someone is using the Mac"); return }
                try await job.prepare()
                if let time = try await time(job, audio, executor, parser, catalog) { times.append(time) }
                try await job.tidy()
                before?.activate()
                try await Task.sleep(for: .milliseconds(500))
            }
            let sorted = times.sorted()
            print(job.name, "| middle:", sorted.isEmpty ? "none" : String(format: "%.2f", sorted[sorted.count / 2]),
                  "| all:", sorted.map { String(format: "%.2f", $0) }.joined(separator: " "))
        }
        setVolume(sound)
    }

    /// Seconds from the last sound until Nimble starts on the task. It stops right there, so nothing on the screen changes.
    static func starts(folder: URL, rounds: Int) async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let catalog = AppCatalog.scan(), executor = Executor(catalog: catalog), parser = CommandParser(appNames: catalog.names)
        for name in ["window", "notes", "volume", "calculator", "youtube", "search", "email"] {
            let audio = try AVAudioFile(forReading: folder.appending(path: "\(name).wav"))
            var times: [Double] = []
            for _ in 0..<rounds {
                var started = false
                executor.willStart = { started = true }
                if let time = try await time(Job(name: name, isDone: { started }), audio, executor, parser, catalog) { times.append(time) }
            }
            let sorted = times.sorted()
            print(name, "| starts, middle:", sorted.isEmpty ? "none" : String(format: "%.2f", sorted[sorted.count / 2]),
                  "| all:", sorted.map { String(format: "%.2f", $0) }.joined(separator: " "))
        }
    }

    /// Does three things for real, says "undo that" after each, and checks that the Mac is back as it was.
    static func tryUndo() async throws {
        setvbuf(stdout, nil, _IOLBF, 0)
        let calculator = "com.apple.calculator", editor = "com.apple.TextEdit", catalog = AppCatalog.scan()
        let executor = Executor(catalog: catalog), parser = CommandParser(appNames: catalog.names)
        let before = NSWorkspace.shared.frontmostApplication, sound = volume()
        func say(_ words: String) async throws {
            guard case .local(let commands) = parser.parse(words) else { return print("  needs AI:", words) }
            executor.begin(words) // As the app does for every new request.
            for command in commands { try await executor.run(try await executor.prepare(command, isFromAI: false)) }
            try await Task.sleep(for: .milliseconds(900))
        }
        func check(_ name: String, _ words: String, did: () -> Bool, isBack: () -> Bool) async throws {
            try await say(words)
            let worked = did()
            try await say("undo that")
            print("undo \(name):", worked && isBack() ? "OK" : "FAILED (did it: \(worked), back: \(isBack()))")
        }
        guard await handsAreOff(for: quietBetween) else { return print("STOPPED: someone is using the Mac") }
        defer { setVolume(sound) }
        setVolume(50)
        let level = volume()
        try await check("volume", "turn the volume down", did: { volume() < level }, isBack: { abs(volume() - level) <= 1 })
        try await quit(calculator)
        try await check("open app", "open calculator", did: { hasWindow(calculator) }, isBack: { app(calculator) == nil })
        try await front(editor)
        try await executor.run(try await executor.prepare(.placeWindow(.center), isFromAI: false))
        try await Task.sleep(for: .milliseconds(500))
        let frame = windowFrame(editor)
        try await check("window", "move this to the left", did: { windowFrame(editor) != frame }, isBack: { abs(windowFrame(editor).minX - frame.minX) < 3 && abs(windowFrame(editor).width - frame.width) < 3 })
        before?.activate()
    }

    private static func jobs(_ executor: Executor) -> [Job] {
        let calculator = "com.apple.calculator", editor = "com.apple.TextEdit"
        var frame = CGRect.zero, level = 0
        let closeTab = {
            if executor.isOnOwnTab { _ = InputSender.press(KeyCombo("w", [.command])) }
            try await Task.sleep(for: .milliseconds(500))
        }
        func isShowing(_ host: String) -> Bool {
            guard executor.isOnOwnTab, let app = NSWorkspace.shared.frontmostApplication, !ScreenReader.isLoading(app) else { return false }
            return ScreenReader.pageAddress(of: app)?.host()?.contains(host) == true
        }
        return [
            Job(name: "calculator", prepare: { try await quit(calculator) }, isDone: { hasWindow(calculator) }, tidy: { try await quit(calculator) }),
            Job(name: "notes", isDone: { hasWindow("com.apple.Notes") }),
            Job(name: "volume", prepare: { setVolume(50); level = volume() }, isDone: { volume() < level }),
            Job(name: "window", stage: editor, prepare: {
                try await front(editor)
                try await executor.run(try await executor.prepare(.placeWindow(.center), isFromAI: false))
                try await Task.sleep(for: .milliseconds(300))
                frame = windowFrame(editor)
            }, isDone: { windowFrame(editor).minX < frame.minX - 5 }),
            Job(name: "search", rounds: 5, isDone: { isShowing("booking.") }, tidy: closeTab),
            Job(name: "youtube", rounds: 5, isDone: { isShowing("youtube.") }, tidy: closeTab),
            Job(name: "email", rounds: 5, isDone: { isShowing("mail.google.") || hasWindow("com.apple.mail") }, tidy: closeTab),
        ]
    }

    /// Seconds from the last sound until the task is finished. Below zero means it was done before the sentence was.
    private static func time(_ job: Job, _ audio: AVAudioFile, _ executor: Executor, _ parser: CommandParser, _ catalog: AppCatalog) async throws -> Double? {
        let listener = VoiceListener()
        try await listener.startRecognizer(hints: catalog.names)
        let router = PhraseRouter(listener: listener)
        var heard = "", problem = "", hasRun = false
        router.isInstant = parser.canRunImmediately
        router.patience = { parser.parse($0).patience }
        router.onPhrase = { text in
            guard !hasRun else { return }
            hasRun = true
            heard = text
            guard case .local(let commands) = parser.parse(text) else { problem = "needs AI"; return }
            Task {
                do { for command in commands { try await executor.run(try await executor.prepare(command, isFromAI: false)) } } catch { problem = "\(error)" }
            }
        }
        defer { listener.stop(); withExtendedLifetime(router) {} }
        audio.framePosition = 0
        let rate = audio.processingFormat.sampleRate, spoken = try lastSound(audio), start = clock.now
        let playing = Task {
            audio.framePosition = 0
            while audio.framePosition < audio.length, let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(rate / 50)) {
                try audio.read(into: buffer, frameCount: AVAudioFrameCount(rate / 50))
                listener.append(buffer)
                try await Task.sleep(until: start + .seconds(Double(audio.framePosition) / rate), clock: clock)
            }
        }
        defer { playing.cancel() }
        while clock.now - start < timeLimit, problem.isEmpty {
            if hasRun, job.isDone() {
                let took = (clock.now - start) / .seconds(1) - spoken
                print("  \(job.name): heard “\(heard)”", String(format: "%.2f", took))
                return took
            }
            try await Task.sleep(for: .milliseconds(5))
        }
        print("  \(job.name): FAILED, heard “\(heard)”", problem)
        return nil
    }

    private static func lastSound(_ audio: AVAudioFile) throws -> Double {
        guard let whole = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)) else { return 0 }
        try audio.read(into: whole)
        guard let samples = whole.floatChannelData?[0] else { return 0 }
        let last = (0..<Int(whole.frameLength)).last { abs(samples[$0]) > 0.01 } ?? 0
        return Double(last) / audio.processingFormat.sampleRate
    }

    /// Never takes the screen from someone who is typing or moving the mouse.
    private static func handsAreOff(for quiet: Double) async -> Bool {
        let deadline = clock.now + longestWait
        while clock.now < deadline {
            let kinds: [CGEventType] = [.keyDown, .mouseMoved, .leftMouseDown, .scrollWheel]
            if kinds.allSatisfy({ CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: $0) > quiet }) { return true }
            try? await Task.sleep(for: .milliseconds(200))
        }
        return false
    }

    private static func app(_ id: String) -> NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: id).first }
    private static func windowFrame(_ id: String) -> CGRect { app(id).flatMap(ScreenReader.window).flatMap(ScreenReader.frame) ?? .zero }
    private static func hasWindow(_ id: String) -> Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id && windowFrame(id).width > 0 }

    private static func front(_ id: String) async throws {
        app(id)?.activate()
        for _ in 0..<100 where !hasWindow(id) { try await Task.sleep(for: .milliseconds(20)) }
    }

    private static func quit(_ id: String) async throws {
        app(id)?.terminate()
        for _ in 0..<100 where app(id) != nil { try await Task.sleep(for: .milliseconds(20)) }
        try await Task.sleep(for: .milliseconds(300))
    }

    private static func volume() -> Int { Int(NSAppleScript(source: "output volume of (get volume settings)")?.executeAndReturnError(nil).int32Value ?? 0) }
    private static func setVolume(_ level: Int) { NSAppleScript(source: "set volume output volume \(level)")?.executeAndReturnError(nil) }
}
#endif
