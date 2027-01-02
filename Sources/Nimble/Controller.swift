import AppKit
import NimbleCore
import Observation

@MainActor @Observable
final class Controller {
    enum Mode { case off, listening, resting, working, confirming }

    private(set) var mode = Mode.off
    private(set) var heard = ""
    private(set) var status = "\(Preferences.shared.shortcut.name) to talk"
    private(set) var pending: PreparedAction?
    private(set) var needsSignIn = false
    /// Nimble's own AI couldn't do it, and ChatGPT isn't connected yet.
    private(set) var offersHelp = false
    private(set) var level = 0.0
    /// Shown only when it is stuck or needs the person.
    private(set) var why = ""
    /// The facts behind a yes or no question, such as dates and price.
    private(set) var facts = ""

    @ObservationIgnored private let parser: CommandParser
    @ObservationIgnored private let executor: Executor
    @ObservationIgnored private let catalog: AppCatalog
    @ObservationIgnored private let voice: VoiceListener
    @ObservationIgnored private let router: PhraseRouter
    @ObservationIgnored private let brain: Brain
    /// Says why Nimble can't work yet, such as no plan. Nil means go ahead.
    @ObservationIgnored var blocker: () -> String? = { nil }
    /// The bar has to be on screen for a timer to be seen.
    @ObservationIgnored var onRing: () -> Void = {}
    @ObservationIgnored var openWindow: () -> Void = {}
    /// Commands left before a plan is needed, all without the AI. Nil means there is a plan.
    @ObservationIgnored var freeLeft: () -> Int? = { nil }
    @ObservationIgnored var onFreeCommand: () -> Void = {}
    /// Says how far Nimble's own AI is while it is still being downloaded.
    @ObservationIgnored var aiWait: () -> String? = { nil }
    /// While the settings page tests the voice, words are shown but never carried out.
    private(set) var isTestingVoice = false
    /// During the introduction it only opens apps, so it works before there is an account or an AI.
    private(set) var isPracticing = false
    /// What Nimble last put in a reply that wasn't sent, so only its own words are ever replaced.
    @ObservationIgnored private var lastReply: String?
    private(set) var hasPracticed = false
    private(set) var practiceHint = ""
    @ObservationIgnored var onPracticed: () -> Void = {}
    /// Nimble just finished something and isn't listening, so it's a good moment to ask one question.
    @ObservationIgnored var onQuiet: () -> Void = {}
    @ObservationIgnored private let labels = NumberOverlay()
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var answer: CheckedContinuation<Reply, Never>?
    @ObservationIgnored private var micOn = false
    @ObservationIgnored private var isMacPlaying = false
    @ObservationIgnored private var jobID = UUID()
    @ObservationIgnored private var agent: Agent?
    @ObservationIgnored private var approved: Set<String> = []
    @ObservationIgnored private var history: [String] = []
    @ObservationIgnored private var isStarting = false
    @ObservationIgnored private var early: (request: String, work: Task<Agent.Ahead, Error>)?
    /// One early answer per sentence, so pauses never add up to wasted AI use.
    @ObservationIgnored private var hasThoughtAhead = false

    /// The request the AI is working on now.
    @ObservationIgnored private var task: String?
    /// Stopped a moment ago. A new request right after it is a switch, so its page goes too.
    @ObservationIgnored private var stopped: (task: String, at: ContinuousClock.Instant)?
    /// Work that was told to end and is still ending.
    @ObservationIgnored private var ending: Task<Void, Never>?

    private static let historyKept = 6
    private static let switchTime: Duration = .seconds(6)
    /// The old task can't do anything once it is cancelled, so the new one never waits long for it.
    private static let longestEnding: Duration = .milliseconds(400)
    private static let admire: Duration = .milliseconds(1400)

    init(catalog: AppCatalog, hub: AIHub) {
        brain = Brain(hub: hub)
        self.catalog = catalog
        voice = VoiceListener()
        parser = CommandParser(appNames: catalog.names)
        executor = Executor(catalog: catalog)
        router = PhraseRouter(listener: voice)
        router.isInstant = { [weak self] in self?.isInstant($0) ?? false }
        router.understand = { [weak self] in self?.understand($0, $1) ?? $0 }
        router.patience = { [weak self] in self?.patience(for: $0) }
        router.onLikely = { [weak self] in self?.thinkAhead($0) }
        router.onMoreWords = { [weak self] in self?.dropAhead() }
        router.onPhrase = { [weak self] in self?.handlePhrase($0) }
        router.onHeard = { [weak self] in if let self, mode != .resting { heard = $0 } }
        executor.mac.onTimer = { [weak self] in self?.ring($0) }
        voice.onLevel = { [weak self] in self?.level = $0 }
        voice.onPlaying = { [weak self] in self?.playing($0) }
        voice.onProblem = { [weak self] in self?.turnOff(because: $0) }
        SpeechFiles.onProgress = { [weak self] in self?.showDownload($0) }
        SpeechFiles.warmUp()
        warmUp()
    }

    /// Songs and videos never say "Nimble", so the name tells them apart from the person.
    private func playing(_ isPlaying: Bool) {
        isMacPlaying = isPlaying
        guard mode == .listening, work == nil else { return }
        status = idleStatus
    }

    /// A timer is over. Shown even when something else is going on, and heard twice.
    private func ring(_ words: String) {
        status = words
        why = words
        NSSound(named: "Glass")?.play()
        Task { try? await Task.sleep(for: .seconds(1.2)); NSSound(named: "Ping")?.play() }
        onRing()
    }

    private var idleStatus: String {
        guard micOn else { return "\(Preferences.shared.shortcut.name) to talk" }
        return isMacPlaying ? "Sound is on. Say “Nimble” first" : "Listening."
    }

    /// Old words and news go once they have been read. A reason, or something only the person can do, stays for when they look.
    func settle() {
        guard work == nil, pending == nil, mode == .listening || mode == .off, !isStarting, !isPracticing, !isTestingVoice else { return }
        heard = ""
        if why.isEmpty, !needsSignIn { status = idleStatus }
    }

    /// Only shown to someone who is waiting to talk.
    private func showDownload(_ done: Double) {
        guard isStarting, !micOn else { return }
        status = "Getting your Mac ready to listen, \(Int(done * 100))%"
        practiceHint = status
    }

    func warmUp() { Task { await brain.warmUp() } }

    /// Also runs when someone logs out, so the next person never inherits the conversation.
    func aiChanged() {
        stop()
        history = []
        needsSignIn = false
        dismissDetails()
        status = "\(Preferences.shared.shortcut.name) to talk"
        Task { await brain.reset(); await brain.warmUp() }
    }

    func testVoice(_ isOn: Bool) {
        heard = ""
        isTestingVoice = isOn
        if isOn != micOn { toggleListening() }
    }

    func practice(_ isOn: Bool) {
        if !isOn, micOn { turnOff() }
        isPracticing = isOn
        practiceHint = ""
        if isOn { heard = ""; hasPracticed = false }
        status = "\(Preferences.shared.shortcut.name) to talk"
    }

    private func tryOut(_ text: String) {
        heard = text
        guard case .local(let commands) = parser.parse(text), let command = commands.first, case .openApp = command else {
            practiceHint = "I heard “\(text)”. Try “open Notes”."
            heard = ""
            return
        }
        Task {
            do {
                try await executor.run(try await executor.prepare(command, isFromAI: false))
                turnOff()
                hasPracticed = true
                Preferences.shared.hasWon = true
                Sounds.playDone()
                try await Task.sleep(for: Self.admire) // Long enough to see that it worked.
                if isPracticing { onPracticed() }
            } catch { practiceHint = (error as? LocalizedError)?.errorDescription ?? "That didn't open. Try “open Notes”."; heard = "" }
        }
    }

    /// Restarts listening on the newly picked microphone.
    func microphoneChanged() {
        guard micOn else { return }
        turnOff()
        toggleListening()
    }

    // MARK: Listening

    func toggleListening() {
        if micOn { return turnOff() }
        guard !isStarting else { return }
        if !isPracticing, let reason = blocker() {
            status = reason
            return openWindow()
        }
        isStarting = true
        Task {
            defer { isStarting = false }
            guard await VoiceListener.requestAccess() else {
                status = "Allow Nimble under Microphone in System Settings > Privacy & Security."
                practiceHint = status
                return
            }
            do {
                try await voice.start(hints: catalog.names)
                micOn = true
                mode = .listening
                Sounds.playStart()
                warmUp() // The connection is ready before the first words are finished.
                status = isPracticing ? "Say “open Notes”" : Preferences.shared.hasWon ? idleStatus : "Try “open Safari”"
            } catch { voice.stop(); status = error.localizedDescription; practiceHint = status }
        }
    }

    private func turnOff(because reason: String = "Microphone off.") {
        stop()
        voice.stop()
        micOn = false
        isMacPlaying = false
        isTestingVoice = false
        mode = .off
        status = reason
        if isPracticing, !hasPracticed, reason != "Microphone off." { practiceHint = reason }
        if !isPracticing { onQuiet() }
    }

    private static func plain(_ text: String) -> String {
        text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
    }

    /// Starts the AI while Nimble makes sure the sentence is over. Nothing runs until it is.
    private func thinkAhead(_ text: String) {
        guard mode == .listening, work == nil, !hasThoughtAhead, !isTestingVoice, !isPracticing, brain.isConnected,
              freeLeft() == nil, blocker() == nil, AXIsProcessTrusted(), case .needsAI(let request) = parser.parse(text) else { return }
        hasThoughtAhead = true
        let helper = Agent(executor: executor, brain: brain, perform: { _ in }, report: { _, _, _ in }), background = background
        early = (request, Task { try await helper.thinkAhead(request, background: background) })
    }

    private func dropAhead() {
        early?.work.cancel()
        early = nil
    }

    /// The early answer, only if it was for these same words and the same app is still in front.
    private func takeAhead(for request: String) async -> Agent.Ahead? {
        guard let early else { return nil }
        self.early = nil
        guard Self.words(early.request) == Self.words(request) else { early.work.cancel(); return nil }
        let answer = try? await withTaskCancellationHandler { try await early.work.value } onCancel: { early.work.cancel() }
        guard let answer, !Task.isCancelled, answer.app == NSWorkspace.shared.frontmostApplication?.processIdentifier else { return nil }
        await brain.keepAhead()
        return answer
    }

    private static func words(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }

    private var background: String { history.isEmpty ? "" : "Earlier, oldest first:\n\(history.joined(separator: "\n"))\n" }

    /// What was just done without the AI, so "it" and "that" make sense to it. Only the newest, so it has little to read.
    private func note(_ request: String) { history = (history.filter { !$0.hasPrefix(Self.quickNote) } + ["\(Self.quickNote)\(request). Done."]).suffix(Self.historyKept) }
    private static let quickNote = "Just now they said: "

    /// Answers, practice and words said during a task are kept exactly as they were heard.
    private func understand(_ text: String, _ guesses: [String]) -> String {
        guard mode == .listening || mode == .working, !isPracticing, !isTestingVoice, !["stop listening", "go to sleep"].contains(Self.plain(text)) else { return text }
        return parser.understand(text, guesses: guesses)
    }

    private func isInstant(_ text: String) -> Bool {
        switch mode {
        case .resting: Self.plain(text).hasSuffix("wake up")
        case .confirming: ["no", "stop", "cancel"].contains(Self.plain(text))
        default: !isTestingVoice && parser.canRunImmediately(text)
        }
    }

    private func patience(for text: String) -> Duration? {
        if mode == .confirming || mode == .resting { return nil }
        if task != nil, case .switchTo(let next) = parser.duringWork(text) { return parser.parse(next).patience }
        return parser.parse(text).patience
    }

    func handlePhrase(_ text: String) {
        hasThoughtAhead = false
        guard !isTestingVoice else { return }
        if isPracticing { return tryOut(text) }
        let phrase = Self.plain(text)
        switch mode {
        case .resting:
            guard phrase.hasSuffix("wake up") else { return }
            mode = .listening
            status = "Listening."
        case .confirming:
            switch Reply(text) {
            case .change where isLeaving(text): during(text)
            case .unclear: status = "Yes, no, or a change?"
            case let reply: answerQuestion(reply)
            }
        case .working where task != nil: during(text)
        default: submit(text)
        }
    }

    /// Typed words mean the same as spoken ones.
    func type(_ text: String) { mode == .working && task != nil ? during(text) : submit(text) }

    /// A new request ends the task at once. Anything else said during it changes the task, and is never lost.
    private func during(_ text: String) {
        switch parser.duringWork(text) {
        case .stop: stop()
        case .drop: drop()
        case .switchTo(let next): submit(next)
        case .aside(let commands): Task { for command in commands { try? await executor.run(try await executor.prepare(command, isFromAI: false)); if let reply = executor.reply { status = reply } } }
        case .detail:
            guard let agent else { return submit(text) }
            agent.add(text)
            status = "Got it"
        }
    }

    /// Instead of a yes or no, they asked for something else.
    private func isLeaving(_ text: String) -> Bool {
        switch parser.duringWork(text) {
        case .drop, .switchTo: task != nil
        default: false
        }
    }

    /// Ends the task and closes the pages it opened.
    private func drop() {
        stop()
        stopped = nil
        let old = ending
        ending = Task {
            await Self.wait(for: old)
            await executor.closeTask()
        }
        status = "Dropped it"
    }

    // MARK: Doing

    func submit(_ text: String) {
        heard = text
        let phrase = Self.plain(text)
        if ["stop listening", "go to sleep"].contains(phrase) {
            stop()
            mode = micOn ? .resting : .off
            status = "Resting. Say “wake up” when you need me."
            return
        }
        if let next = parser.afterDropping(text) {
            guard next.isEmpty else { return submit(next) }
            dropAhead()
            heard = ""
            return status = "Okay"
        }
        let parsed = parser.parse(text)
        if case .needsAI = parsed {} else { dropAhead() }
        if parsed.asksAI, blocker() == nil, freeLeft() != nil { return explainAI() }
        if parsed.asksAI, blocker() == nil, !brain.isConnected, let wait = aiWait() { return explainWait(wait) }
        if let stopped, .now - stopped.at < Self.switchTime, case .switchTo = parser.duringWork(text) { task = stopped.task }
        stopped = nil
        switch parsed {
        case .empty: return
        case .local([.stop]): stop()
        case .local(let commands): begin {
            guard try await self.performOrThink(commands, text) else { return }
            self.note(text)
            if !Self.costsNothing(commands) { self.countFree() }
        }
        case .localThenAsk(let commands, let question): begin {
            guard try await self.performOrThink(commands, text) else { return }
            self.status = question
            self.countFree()
            self.history = (self.history + ["They asked: \(text). You opened one that fits and asked: \(question)"]).suffix(Self.historyKept)
        }
        case .headStart(let first, let request): begin { try await self.think(request, opening: .steps(first)) }
        case .needsAI(let request): begin { try await self.think(request) }
        case .write(let mail): begin { try await self.write(mail) }
        case .reply(let reply): begin { try await self.answer(reply) }
        }
    }

    private static func costsNothing(_ commands: [Command]) -> Bool {
        commands.allSatisfy { if case .mac(.tell) = $0 { true } else if case .mac(.say) = $0 { true } else if case .closeOpened = $0 { true } else { [.showNumbers, .undoLast, .closeLast].contains($0) } }
    }

    /// Doesn't use up a free command.
    private func explainAI() {
        status = "That one needs AI"
        why = "It starts with your free week. For now, try “\(Ideas.instant.randomElement()?.phrases.first ?? "Open Notes")”."
    }

    private func explainWait(_ wait: String) {
        status = wait
        why = "Simple things already work, like “\(Ideas.instant.randomElement()?.phrases.first ?? "Open Notes")”."
    }

    private func countFree() {
        guard freeLeft() != nil else { return }
        onFreeCommand()
        let left = freeLeft() ?? 0
        status += left == 0 ? " · that was your last free one" : " · \(left) free left"
        guard left == 0 else { return }
        Task {
            try? await Task.sleep(for: Self.admire) // Long enough to see that it worked.
            if micOn { turnOff() }
            openWindow()
        }
    }

    func respond(_ isApproved: Bool) { answerQuestion(isApproved ? .yes : .no) }

    private func answerQuestion(_ reply: Reply) {
        answer?.resume(returning: reply)
        answer = nil
        pending = nil
        if mode == .confirming { mode = .working; status = "On it" }
    }

    func dismissDetails() {
        offersHelp = false
        why = ""
        facts = ""
    }

    func stop() {
        dropAhead()
        if let task { stopped = (task, .now) }
        task = nil
        ending = work ?? ending
        work?.cancel()
        work = nil
        agent = nil
        respond(false)
        dismissDetails()
        hideNumbers()
        mode = micOn ? .listening : .off
        status = "Stopped."
    }

    private func begin(_ job: @escaping () async throws -> Void) {
        if let reason = blocker() {
            status = reason
            return openWindow()
        }
        guard AXIsProcessTrusted() else {
            status = "Turn on Nimble in System Settings > Privacy & Security > Accessibility."
            Task { await Permission.control.ask() }
            return
        }
        let previous = work ?? ending, dropped = task
        previous?.cancel()
        (ending, agent, task) = (nil, nil, nil)
        if let dropped { history = (history + ["They asked: \(dropped). They dropped it for something else."]).suffix(Self.historyKept) }
        respond(false)
        dismissDetails()
        approved = []
        mode = .working
        let id = UUID()
        jobID = id
        work = Task {
            if let previous { // A half-finished answer must not be mistaken for the next one.
                await brain.reset()
                await Self.wait(for: previous)
            }
            // Not stopped halfway by yet another request, or the tab would stay.
            if dropped != nil { await Task { await executor.closeTask() }.value }
            var isDone = false
            do { try await job(); isDone = true } catch { if jobID == id, !Task.isCancelled { show(error) } }
            guard jobID == id else { return } // The next one has already started over.
            guard !Task.isCancelled else { return await brain.reset() }
            work = nil
            agent = nil
            task = nil
            heard = "" // What happened matters now, not what was said.
            mode = micOn ? .listening : .off
            if isDone { finished() }
        }
    }

    private static func wait(for old: Task<Void, Never>?) async {
        guard let old else { return }
        await withCheckedContinuation { (over: CheckedContinuation<Void, Never>) in
            var waiting: CheckedContinuation<Void, Never>? = over
            func go() { waiting?.resume(); waiting = nil }
            Task { await old.value; go() }
            Task { try? await Task.sleep(for: longestEnding); go() }
        }
    }

    private func finished() {
        Sounds.playDone()
        let choices = Preferences.shared
        choices.commandsDone += 1
        Usage.addDone()
        if !choices.hasWon { // Their very first one, when they skipped the practice.
            choices.hasWon = true
            status = "It worked!" + (freeLeft().map { " \($0) free left" } ?? "")
        }
        guard !micOn else { return }
        Task {
            try? await Task.sleep(for: Self.admire)
            if mode == .off { onQuiet() }
        }
    }

    /// Every failure says what happened.
    private func show(_ error: Error) {
        if error is Executor.Ambiguous {
            showNumbers(executor.numbered)
            status = "Which one?"
            why = "There's more than one match. Say “click” and a number."
            return
        }
        if let problem = error as? AIProblem, problem.needsSetup { needsSignIn = true }
        status = "I couldn't finish"
        why = (error as? LocalizedError)?.errorDescription ?? "Something unexpected went wrong: \(error.localizedDescription)"
    }

    /// Without the AI when possible. Returns false if the AI had to take over.
    @discardableResult
    private func performOrThink(_ commands: [Command], _ request: String) async throws -> Bool {
        executor.begin(request)
        do { try await perform(commands, isFromAI: false); return true } catch let error as ActionError where error.isUnclear && brain.isConnected && freeLeft() == nil {
            try await think(request, opening: .stuck(error.message))
            return false
        }
    }

    private func perform(_ commands: [Command], isFromAI: Bool) async throws {
        for (index, command) in commands.enumerated() {
            try Task.checkCancellation()
            if command == .stop { return stop() }
            if command == .showNumbers {
                showNumbers(await executor.readScreen())
                status = "Say “click” and a number."
                continue
            }
            let action = try await executor.prepare(command, isFromAI: isFromAI)
            try Task.checkCancellation()
            hideNumbers()
            let isRemembered = !action.mustAskEveryTime && approved.contains(action.summary)
            if action.needsConfirmation && !isRemembered {
                switch await confirm(action) {
                case .yes: approved.insert(action.summary)
                case .change(let words) where isFromAI: throw Agent.Changed(words: words)
                default:
                    if isFromAI { throw Agent.Declined() }
                    throw ActionError(message: "You said no, so I didn't do it.")
                }
                try Task.checkCancellation()
                try await bringBack(action.app)
            }
            try await executor.run(action)
            if !isFromAI { status = executor.reply ?? Self.short(command) ?? action.summary }
            if index < commands.count - 1 { try await Task.sleep(for: .milliseconds(isFromAI ? 60 : 120)) }
        }
    }

    /// A search address is long, so only the website's name is shown.
    private static func short(_ command: Command) -> String? {
        if case .openResult = command { return "Opened it" }
        if command == .undoLast { return "Took it back" }
        if command == .closeLast { return "Closed it" }
        guard case .openURL(let address) = command, let host = URL(string: address)?.host() else { return nil }
        return "Opened \(host.replacing("www.", with: ""))"
    }

    /// Clicking yes can leave another app in front, so return to the right one first.
    private func bringBack(_ app: NSRunningApplication?) async throws {
        for _ in 0..<20 {
            app?.activate()
            try await Task.sleep(for: .milliseconds(60))
            if NSWorkspace.shared.frontmostApplication == app { return }
        }
        throw ActionError(message: "I couldn't get back to \(app?.localizedName ?? "the app").")
    }

    private func showNumbers(_ elements: [ScreenElement]) {
        labels.show(elements)
        executor.areNumbersVisible = true
    }

    private func hideNumbers() {
        labels.hide()
        executor.areNumbersVisible = false
    }

    private func confirm(_ action: PreparedAction) async -> Reply {
        pending = action
        mode = .confirming
        status = "Yes, no, or a change?"
        return await withCheckedContinuation { answer = $0 }
    }

    /// The AI writes, Gmail shows it, and nothing is sent before a yes.
    private func write(_ mail: MailRequest) async throws {
        task = mail.request
        status = "Writing to \(mail.to)"
        let draft = try await brain.write(mail)
        try Task.checkCancellation()
        executor.begin(mail.request)
        try await perform([.openURL(mail.address(for: draft))], isFromAI: false)
        let ready: (app: NSRunningApplication, address: String?)
        do { ready = try await executor.prepareMail(mail) } catch let error as ActionError where error.isUnclear {
            return try await think(mail.request, opening: .stuck(error.message))
        }
        try Task.checkCancellation()
        history = (history + ["They asked: \(mail.request). You wrote it and it is open in Gmail."]).suffix(Self.historyKept)
        guard let address = ready.address else {
            status = "Who is \(mail.to)?"
            why = "The email is written. Pick the right address, then say “send it”."
            return
        }
        facts = draft.body
        let question = PreparedAction(command: .press(.init("return", [.command])), target: nil, app: ready.app, summary: "Send it to \(address)?", needsConfirmation: true, mustAskEveryTime: true)
        let reply = await confirm(question)
        facts = ""
        try Task.checkCancellation()
        switch reply {
        case .yes:
            try await bringBack(ready.app)
            try await executor.sendMail(in: ready.app)
            status = "Sent to \(mail.to)"
        case .change(let words): try await think("In the open email to \(mail.to), change this: \(words). Then send it.", opening: .stuck("The person wants a change first."))
        case .no, .unclear:
            status = "Not sent"
            why = "It’s open in Gmail, and saved in your drafts."
        }
    }

    /// Opens the email, has the answer written while the reply box opens, and asks before sending.
    private func answer(_ reply: MailReply) async throws {
        guard !MailAnswerer.isElsewhere else { return try await think(reply.request) }
        task = reply.request
        status = reply.name.map { "Finding \($0)’s email" } ?? "Reading the email"
        executor.begin(reply.request)
        var found = try await MailAnswerer.here(reply)
        if found == nil {
            guard reply.target != .open else { return try await think(reply.request) }
            if MailAnswerer.page?.host() == "mail.google.com" { executor.stayInFrontTab() } // No second Gmail.
            try await perform([.openURL(reply.address(near: MailAnswerer.page))], isFromAI: false)
            found = try await MailAnswerer.openFromList(reply)
        }
        guard let mail = found else { return }
        try Task.checkCancellation()
        let who = mail.sender.isEmpty ? reply.name ?? "them" : mail.sender, note = reply.note(mail: mail.text, sender: mail.sender)
        status = "Writing to \(who)"
        async let written = text(for: reply, note)
        let box = try await MailAnswerer.openBox(mail)
        var body = try await written, old = lastReply
        while true {
            try Task.checkCancellation()
            try await MailAnswerer.fill(body, replacing: old, in: box, of: mail.app)
            lastReply = body
            facts = body
            let question = PreparedAction(command: .press(.init("return", [.command])), target: nil, app: mail.app, summary: "Send it to \(who)?", needsConfirmation: true, mustAskEveryTime: true)
            let said = await confirm(question)
            facts = ""
            try Task.checkCancellation()
            switch said {
            case .yes:
                try await bringBack(mail.app)
                try await executor.sendReply(in: mail.app)
                lastReply = nil
                status = "Sent to \(who)"
                history = (history + ["They asked: \(reply.request). The reply was sent."]).suffix(Self.historyKept)
                return
            case .change(let words):
                status = "Changing it"
                old = body
                body = try await polite(reply, note + "\n" + MailReply.changing(body, words), after: words)
                try await bringBack(mail.app)
            case .no, .unclear:
                status = "Not sent"
                why = "It’s still in Gmail, and saved in your drafts."
                history = (history + ["They asked: \(reply.request). The reply is written and open in Gmail, not sent."]).suffix(Self.historyKept)
                return
            }
        }
    }

    private func polite(_ reply: MailReply, _ note: String, after words: String = "") async throws -> String {
        for _ in 0..<2 {
            let body = reply.safe(try await brain.write(note, MailReply.instructions).body, after: words)
            if !MailReply.isEmpty(body) { return body }
        }
        throw ActionError(message: "I’m not sure what to answer. Tell me what to say, like “respond saying thank you”.")
    }

    /// Their own words when they said "just say", or else a fuller answer from the AI.
    private func text(for reply: MailReply, _ note: String) async throws -> String {
        if let exact = reply.exact { return exact }
        return try await polite(reply, note)
    }

    private func think(_ request: String, opening: Agent.Opening = .none) async throws {
        let agent = Agent(executor: executor, brain: brain,
                          perform: { [self] in try await perform([$0], isFromAI: true) },
                          report: { [self] say, reason, needsPerson in
                              guard !Task.isCancelled else { return }
                              needsSignIn = false
                              status = say
                              why = needsPerson ? reason : ""
                              facts = reason
                          })
        self.agent = agent
        task = request
        status = "“\(request)”" // Shows what it heard, so a mistake is easy to catch.
        let background = background, ahead = await takeAhead(for: request)
        try Task.checkCancellation()
        do {
            let result = try await agent.run(request, background: background, opening: opening, ahead: ahead) { [self] in try await perform($0, isFromAI: false) }
            history = (history + ["They asked: \(request). You ended with: \(result)"]).suffix(Self.historyKept)
            if agent.gaveUp, brain.couldHaveHelp { offersHelp = true }
        } catch let stop as NeedsPerson {
            await brain.reset() // The page will have changed by the time they say "continue".
            status = "Your turn"
            why = stop.message
            history = (history + ["They asked: \(request). You stopped so they could do this part: \(stop.message)"]).suffix(Self.historyKept)
        } catch is Agent.Declined {
            status = "Okay, I didn't do that"
            why = "Tell me what to do instead, or say “continue”."
            history = (history + ["They asked: \(request). They said no to the last step."]).suffix(Self.historyKept)
        }
    }
}
