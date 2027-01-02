import AppKit
import NimbleCore

/// Works on a request until it is really done: act, look again, adjust, and say why.
@MainActor
final class Agent {
    struct Declined: Error {}
    struct Changed: Error { let words: String }
    /// A first answer asked for while the person was finishing their sentence.
    struct Ahead { let app: pid_t?; let screen: String; let plan: AIPlan }
    enum Opening {
        case none
        /// Runs these while the AI is not involved yet.
        case steps([Command])
        /// Nimble tried by itself and got stuck on this.
        case stuck(String)
    }

    private let executor: Executor
    private let brain: Brain
    private let perform: (Command) async throws -> Void
    private let report: (_ say: String, _ why: String, _ needsPerson: Bool) -> Void
    private var additions: [String] = []
    private static let maxSteps = 40
    private static let maxStuck = 4
    /// ChatGPT, when connected, takes over after this many steps that did nothing, or this many in all.
    private static let stuckBeforeHelp = 2
    private static let stepsBeforeHelp = 12
    /// It gave up, so the person may want to connect ChatGPT.
    private(set) var gaveUp = false
    /// The page gets at least the first, and at most the second, to react before it is read.
    private static let quickestSettle: Duration = .milliseconds(80)
    private static let longestSettle: Duration = .milliseconds(450)
    /// Waiting for a page costs less than asking the AI about a half-loaded one.
    private static let longestLoad: Duration = .milliseconds(1800)

    init(executor: Executor, brain: Brain, perform: @escaping (Command) async throws -> Void,
         report: @escaping (_ say: String, _ why: String, _ needsPerson: Bool) -> Void) {
        self.executor = executor
        self.brain = brain
        self.perform = perform
        self.report = report
    }

    /// Something said while already working. Used at the next step.
    func add(_ words: String) { additions.append(words) }

    /// Returns the last thing the AI said, so later requests can refer to it.
    func run(_ request: String, background: String = "", opening: Opening = .none, ahead: Ahead? = nil,
             open: ([Command]) async throws -> Void = { _ in }) async throws -> String {
        var isStuck = false
        if case .stuck = opening { isStuck = true }
        executor.begin(request, isNewTask: !isStuck)
        (wanted, gaveUp) = (request, false)
        await brain.startRequest()
        var note = Self.firstNote(request, background), goal = request, ahead = ahead
        var lastScreen = "", stuck = 0, wantsPicture = false, hasActed = false, hasFilled = false, opensPage = false
        switch opening {
        case .none: break
        case .stuck(let problem): note += "\nNimble tried this by itself first and got stuck: \(problem) Go on from the screen as it is now."
        case .steps(let first):
            lastScreen = await describeScreen()
            try await open(first)
            note += "\nNimble has already opened the page now on screen for this. Go on from there."
            (hasActed, opensPage) = (true, true)
        }
        /// What ChatGPT is told when it takes over. Nil when it can't.
        func help() async -> String? {
            guard await brain.callHelp() else { return nil }
            report("Asking ChatGPT", "", false)
            return "\(Self.firstNote(goal, background))\nAnother assistant started on this and got stuck. Go on from the screen as it is now."
        }
        for step in 0..<Self.maxSteps {
            let early = ahead
            ahead = nil
            let screen = if let early { early.screen } else { hasActed ? try await settledScreen(after: lastScreen, opensPage: opensPage) : await describeScreen() }
            stuck = screen == lastScreen ? stuck + 1 : 0
            if stuck > 0 { note += "\nThe screen text has not changed since your last step. Don't do the same again. Take the next step, or try another way." }
            if stuck >= Self.stuckBeforeHelp || step == Self.stepsBeforeHelp, let handover = await help() { (note, stuck) = (handover, 0) }
            if stuck >= Self.maxStuck { break }
            if hasFilled, let hint = ForgottenName.hint(in: controls) { note += "\n\(hint)" }
            lastScreen = screen
            if !additions.isEmpty {
                let extra = additions.joined(separator: ". ")
                additions = []
                goal += ". Also: \(extra)"
                executor.add(extra)
                note += "\nThe person just added: \(extra). If that is a different request, drop the old one and do only the new one."
            }
            let picture = wantsPicture ? try await takePicture() : nil
            let plan: AIPlan
            if let early { plan = early.plan } else {
                do { plan = try await ask(note, screen, picture) } catch let problem as AIProblem {
                    try Task.checkCancellation()
                    guard let handover = await help() else { throw problem }
                    plan = try await ask(handover, screen, picture)
                }
            }
            report(plan.say, plan.why, plan.needsPerson && plan.commands.isEmpty)
            if plan.commands.isEmpty && !plan.wantsPicture {
                if additions.isEmpty { return plan.say }
                note = "Still working on: \(goal)"
                continue
            }
            let problem = try await carryOut(plan.commands)
            // Opening something needs no second look. Everything else is checked.
            if plan.isDone, problem == nil, !plan.wantsPicture, additions.isEmpty,
               plan.commands.allSatisfy(\.isSelfEvident) { return plan.say }
            opensPage = plan.commands.contains { if case .openURL = $0 { true } else if case .searchWeb = $0 { true } else { false } }
            // The Mac can see for itself that a last step worked. Money and messages still get a second look from the AI.
            if plan.isDone, problem == nil, !plan.wantsPicture, additions.isEmpty, picture == nil, !plan.commands.isEmpty,
               !RiskWords.needsProof(goal), try await settledScreen(after: screen, opensPage: opensPage) != screen { return plan.say }
            wantsPicture = plan.wantsPicture || (picture != nil && !plan.commands.isEmpty)
            note = "Still working on: \(goal)\n" + (problem.map { "\($0) Adjust and carry on." }
                ?? "Your actions ran. Check the result. If the request is complete, reply done=true with no actions.")
            hasActed = !plan.commands.isEmpty
            hasFilled = plan.commands.contains { if case .fill = $0 { true } else { false } }
        }
        gaveUp = true
        return try await explain(goal)
    }

    static func firstNote(_ request: String, _ background: String) -> String { "\(background)New request: \(request)" }

    /// Asks before the request is confirmed. Nothing runs and nothing is remembered until it is used.
    func thinkAhead(_ request: String, background: String) async throws -> Ahead {
        wanted = request
        await brain.startRequest()
        let app = NSWorkspace.shared.frontmostApplication?.processIdentifier, screen = await describeScreen()
        return Ahead(app: app, screen: screen, plan: try await brain.planAhead(note: Self.firstNote(request, background), screen: screen))
    }

    /// Never just stop: say what is in the way and what the person can do.
    private func explain(_ goal: String) async throws -> String {
        let plan = try await ask("""
            Stop trying: \(goal). In "say", say what you're stuck on in under 5 words. In "why", say in under 15 words
            what is in the way and what the person can do. No actions, done=true, needs_you=true.
            """, await describeScreen(), nil)
        report(plan.say, plan.why, true)
        return plan.say
    }

    private func ask(_ note: String, _ screen: String, _ picture: WindowCamera.Picture?) async throws -> AIPlan {
        let patience = Task { [report] in
            try await Task.sleep(for: .seconds(8))
            report("Still thinking…", "", false)
        }
        defer { patience.cancel() }
        do {
            let plan = try await brain.plan(note: note, screen: screen, picture: picture?.jpeg)
            try Task.checkCancellation()
            return plan
        } catch AIProblem.tooSlow {
            try Task.checkCancellation()
            report("Trying again…", "", false)
            return try await brain.plan(note: note, screen: screen, picture: picture?.jpeg, isRetry: true)
        }
    }

    private func carryOut(_ commands: [Command]) async throws -> String? {
        for command in commands {
            try Task.checkCancellation()
            guard additions.isEmpty else { return "The person said something new, so the remaining actions were not run." }
            do {
                try await perform(command)
                try await Task.sleep(for: .milliseconds(30))
            } catch let error as ActionError {
                return "That failed: \(error.message)"
            } catch let error as Changed {
                additions.append(error.words)
                return "The person did not approve that action and asked for something different."
            }
        }
        return nil
    }

    private func takePicture() async throws -> WindowCamera.Picture? {
        guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
        let picture = try await WindowCamera.capture(app)
        executor.pictureFrame = picture.frame
        return picture
    }

    /// Goes on as soon as the page has changed and stopped moving, instead of always waiting the full time.
    func settledScreen(after old: String, opensPage: Bool) async throws -> String {
        let clock = ContinuousClock(), start = clock.now
        try await Task.sleep(for: Self.quickestSettle)
        var screen = await describeScreen()
        while true {
            let isLoading = NSWorkspace.shared.frontmostApplication.map(ScreenReader.isLoading) ?? false
            let isWaiting = isLoading || (opensPage && screen == old)
            guard clock.now - start < (isWaiting ? Self.longestLoad : Self.longestSettle) else { return screen }
            try await Task.sleep(for: .milliseconds(60))
            let next = await describeScreen()
            if next == screen, next != old, !isLoading { return next }
            screen = next
        }
    }

    /// What was on screen at the last look.
    private var controls: [ScreenText.Control] = []
    private var wanted = ""

    func describeScreen() async -> String {
        controls = await executor.readScreen().map { ScreenText.Control(role: $0.role, label: $0.label, near: $0.near, value: $0.value) }
        let today = Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Locale(identifier: "en_US")))
        return ScreenText.describe(app: NSWorkspace.shared.frontmostApplication?.localizedName ?? "none", today: today,
                                   controls: controls, texts: executor.texts, request: wanted, limit: brain.limit)
    }
}
