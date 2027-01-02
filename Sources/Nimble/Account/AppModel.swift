import AppKit
import NimbleCore
import Observation

/// Knows where the person is: signing up, starting the trial, connecting an AI, or done.
@MainActor @Observable
final class AppModel {
    enum Page: Equatable {
        case welcome, goal, source, work, textSize, startUp, review, leave, practice, signUp, logIn, forgot, code(String, AccountService.CodeKind), newPassword
        case permission(Permission), plan, connect, ready, settings
    }
    enum Tab: String, CaseIterable { case home = "Home", ideas = "What you can say", ai = "Your AI", voice = "Voice and shortcuts", privacy = "Privacy and safety", plan = "Plan and usage", developer = "Developer" }

    private(set) var page = Page.welcome
    var tab = Tab.home
    var isMenuOpen = false
    /// Email, password, then the two boxes: one per screen.
    var signUpPart = 0
    private(set) var draftEmail = ""
    private(set) var email = ""
    private(set) var access = Access.unchecked
    private(set) var plan: Subscription?
    private(set) var connection: AIConnection?
    private(set) var chatGPTEmail = ""
    private(set) var models: [AIModel] = []
    private(set) var isBusy = false
    private(set) var isWaitingForCard = false
    private(set) var update: Offer?
    /// Nil until the server has answered.
    private(set) var beta: EarlyVersion?
    private(set) var isUpdating = false
    private(set) var updateProblem = ""
    private(set) var isDeveloper = false
    var offer = PlanOffer.yearly
    var problem = ""
    var note = ""

    /// Nimble's own AI on this Mac.
    let local = LocalModel()
    /// The website's button was pressed before setup got that far.
    @ObservationIgnored private var wantsAI = false
    @ObservationIgnored let hub: AIHub
    @ObservationIgnored let account: AccountService
    @ObservationIgnored var onFinish: () -> Void = {}
    /// Setup is over, so the window gets out of the way and the bar takes over.
    @ObservationIgnored var onReady: () -> Void = {}
    @ObservationIgnored var onConnected: () -> Void = {}
    @ObservationIgnored var onUpdate: () -> Void = {}
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var watch: Task<Void, Never>?
    private static let checkEvery: Duration = .seconds(3)
    private static let showPick: Duration = .milliseconds(380)
    private static let longestCheckout = 400
    private static let shareUsage: Duration = .seconds(UsageQueue.pause)
    private static let usagePerCheck = 4 // So the plan is checked every hour.

    init(hub: AIHub, account: AccountService) {
        self.hub = hub
        self.account = account
        read()
        if knowsNimble { Preferences.shared.hasTried = true }
        if !email.isEmpty, connection != nil { Preferences.shared.hasFinishedSetup = true } // Set up before this introduction existed.
        page = nextPage()
        local.onReady = { [weak self] in // Goes before ChatGPT, which then helps when it gets stuck. Never replaces a key they added themselves.
            guard let self else { return }
            if hub.connection == nil || hub.connection?.provider == .chatGPT { useLocal() }
        }
        local.resumeIfWanted()
        if local.state == .ready, connection == nil, !email.isEmpty { useLocal() }
    }

    // MARK: Where to go

    /// Why Nimble can't work yet, or nil when it can. Read before every command, so it only looks at saved facts.
    var blocker: String? {
        read()
        if email.isEmpty { return "Create your account first" }
        if let left = freeLeft {
            if left == 0 { return "Your \(FreeCommands.limit) free commands are used" }
            // Pictures are only for the AI, so they can wait.
            return [Permission.microphone, .control].first { !$0.isAllowed }.map { "Turn on \($0.title) first" }
        }
        if let missing = Permission.firstMissing { return "Turn on \(missing.title) first" }
        switch access {
        case .none: return "Start your free trial first"
        case .ended: return "Your plan has ended"
        case .unchecked: return "Go online so I can check your plan"
        case .trial, .paid, .free, .paymentFailed: return nil
        }
    }

    /// How many commands are left before a plan is needed. Nil once there is a plan, or was one.
    var freeLeft: Int? { access == .none ? Preferences.shared.free.left : nil }
    func countFree() { Preferences.shared.free = Preferences.shared.free.afterOne() }

    private func read() {
        let saved = account.savedPlan(), session = account.savedSession()
        email = session?.email ?? ""
        plan = saved?.plan
        access = session == nil ? .none : Access.decide(saved?.plan, checked: saved?.userID == session?.userID ? saved?.at : nil, now: .now)
        connection = hub.connection
        isDeveloper = hub.isDeveloper
    }

    /// Someone had an account on this Mac before.
    private var knowsNimble: Bool { UserDefaults.standard.string(forKey: "lastPerson") != nil }

    private func nextPage() -> Page {
        var facts = SetupStep.Facts()
        facts.hasStarted = Preferences.shared.hasStarted || Preferences.shared.hasGoal
        facts.knowsNimble = knowsNimble
        facts.hasGoal = Preferences.shared.hasGoal
        facts.hasSource = Preferences.shared.hasSource
        facts.hasWork = Preferences.shared.hasWork
        facts.hasStartUp = Preferences.shared.hasStartUp
        facts.hasTextSize = Preferences.shared.hasTextSize
        facts.hasTried = Preferences.shared.hasTried
        facts.hasUsedFree = access != .none || Preferences.shared.free.isFinished
        facts.hasFinished = Preferences.shared.hasFinishedSetup
        facts.hasAccount = !email.isEmpty
        facts.hasPlan = access.isAllowed
        facts.hasAI = connection != nil || local.isOnItsWay
        facts.hasAnsweredAI = Preferences.shared.hasAnsweredAI
        facts.canHear = Permission.microphone.isAllowed
        facts.canClick = Permission.control.isAllowed
        facts.canSee = Permission.pictures.isAllowed
        switch SetupStep.next(facts) {
        case .welcome: return .welcome
        case .goal: return .goal
        case .source: return .source
        case .work: return .work
        case .startUp: return .startUp
        case .textSize: return .textSize
        case .microphone: return .permission(.microphone)
        case .practice: return .practice
        case .signUp: return Preferences.shared.hasFinishedSetup || knowsNimble ? .logIn : .signUp
        case .control: return .permission(.control)
        case .pictures: return .permission(.pictures)
        case .plan: return .plan
        case .connect: return .connect
        case .ready: return .ready
        case .done: return .settings
        }
    }

    var progress: Double? {
        switch page {
        case .goal: SetupStep.goal.progress
        case .source: SetupStep.source.progress
        case .work: SetupStep.work.progress
        case .startUp: SetupStep.startUp.progress
        case .textSize: SetupStep.textSize.progress
        case .permission(.microphone): SetupStep.microphone.progress
        case .practice: SetupStep.practice.progress
        case .signUp, .code(_, .signup): SetupStep.signUp.progress
        case .permission(.control): SetupStep.control.progress
        case .permission(.pictures): SetupStep.pictures.progress
        case .connect: SetupStep.connect.progress
        case .ready: SetupStep.ready.progress
        default: nil
        }
    }

    func start() { Preferences.shared.hasStarted = true; moveOn() }

    /// Shows the answer they picked for a moment, then goes on by itself.
    func pick(_ goOn: @escaping () -> Void) {
        let here = page
        Task {
            try? await Task.sleep(for: Self.showPick)
            if page == here { goOn() }
        }
    }
    func choose(_ goal: Goal) { Preferences.shared.choose(goal); go(to: .source) }
    func heard(from place: HeardFrom?) { Preferences.shared.heard(from: place); go(to: .work) }
    func does(_ work: Work?) { Preferences.shared.does(work); go(to: .textSize) }
    func choose(startsWithMac: Bool) {
        if startsWithMac, !StartUp.set(true) { problem = StartUp.problem; return }
        Preferences.shared.hasStartUp = true
        moveOn()
    }
    func choose(isLargeText: Bool) { Preferences.shared.isLargeText = isLargeText; moveOn() }
    func finishPractice() { Preferences.shared.hasTried = true; moveOn() }
    func finishSetup() { Preferences.shared.hasFinishedSetup = true; moveOn(); onReady() }

    func show(_ tab: Tab) { problem = ""; note = ""; self.tab = tab; isMenuOpen = false }
    func go(to page: Page) { isMenuOpen = false; problem = ""; note = ""; signUpPart = 0; self.page = page }

    func moveOn() {
        read()
        let isSettingUp = page != .settings
        go(to: nextPage())
        if wantsAI, page == .connect { downloadAI() }
        if isSettingUp { tab = .home }
        if isSettingUp && page == .settings { onFinish() }
    }

    /// Runs one thing at a time and always says what went wrong.
    private func run(_ work: @escaping () async throws -> Void) {
        guard !isBusy else { return }
        isBusy = true
        problem = ""
        note = ""
        job = Task {
            defer { isBusy = false }
            do { try await work() } catch is CancellationError {} catch is IDToken.Invalid {
                problem = "I couldn't confirm that sign-in was real, so I stopped."
            } catch { problem = (error as? LocalizedError)?.errorDescription ?? "Something went wrong. Please try again." }
        }
    }

    func cancel() { job?.cancel(); isWaitingForCard = false; watch?.cancel() }

    // MARK: Account

    /// The day the current terms on the website were published.
    private static let termsVersion = "2026-12-31"

    /// Checks one small thing at a time, so a mistake shows where it was made.
    func checkEmail(_ typed: String) {
        problem = ""
        guard let email = SignUpRules.cleanEmail(typed) else { problem = "Check your email address."; return }
        draftEmail = email
        signUpPart = 1
    }
    func checkPassword(_ password: String) {
        problem = SignUpRules.problem(with: password, email: draftEmail) ?? ""
        if problem.isEmpty { signUpPart = 2 }
    }

    func signUp(_ typed: String, _ password: String, acceptsTerms: Bool, isAdult: Bool) {
        guard let email = SignUpRules.cleanEmail(typed) else { problem = "Check your email address."; return }
        if let weak = SignUpRules.problem(with: password, email: email) { problem = weak; return }
        guard let consent = SignUpConsent(terms: Self.termsVersion, acceptsTerms: acceptsTerms, isAdult: isAdult, answers: Preferences.shared.answers) else {
            problem = SignUpRules.missingTick(acceptsTerms: acceptsTerms, isAdult: isAdult) ?? ""
            return
        }
        run { [self] in
            if try await account.signUp(email: email, password: password, consent: consent) { go(to: .code(email, .signup)) } else { try await afterLogIn() }
        }
    }

    func logIn(_ typed: String, _ password: String) {
        guard let email = SignUpRules.cleanEmail(typed), !password.isEmpty else { problem = "Fill in your email and password."; return }
        run { [self] in
            do { try await account.logIn(email: email, password: password) } catch AccountService.Problem.notConfirmed {
                try await account.resend(to: email, kind: .signup)
                return go(to: .code(email, .signup))
            }
            try await afterLogIn()
        }
    }

    func confirm(_ typed: String, for email: String, _ kind: AccountService.CodeKind) {
        guard let code = SignUpRules.cleanCode(typed) else { problem = "Type the 6 digits from the email."; return }
        run { [self] in
            try await account.confirm(code, email: email, kind: kind)
            if kind == .recovery { return go(to: .newPassword) }
            try await afterLogIn()
            Task { await account.sayHello() }
        }
    }

    func resend(to email: String, _ kind: AccountService.CodeKind) {
        run { [self] in try await account.resend(to: email, kind: kind); note = "Sent again." }
    }

    func forgot(_ typed: String) {
        guard let email = SignUpRules.cleanEmail(typed) else { problem = "Check your email address."; return }
        run { [self] in try await account.resend(to: email, kind: .recovery); go(to: .code(email, .recovery)) }
    }

    func setPassword(_ password: String) {
        read()
        if let weak = SignUpRules.problem(with: password, email: email) { problem = weak; return }
        run { [self] in try await account.setPassword(password); try await afterLogIn() }
    }

    private func afterLogIn() async throws {
        let person = account.savedSession()?.userID ?? ""
        if let last = UserDefaults.standard.string(forKey: "lastPerson"), last != person { try await forgetAI() }
        UserDefaults.standard.set(person, forKey: "lastPerson")
        _ = try await account.refreshPlan()
        if local.state == .ready, hub.connection == nil { _ = try await hub.connectNimble(); onConnected() }
        moveOn()
    }

    func logOut() {
        run { [self] in
            try await account.logOut()
            let isConfirmed = try await forgetAI()
            read()
            go(to: .logIn)
            if !isConfirmed { note = Self.removeByHand }
        }
    }

    func deleteAccount() {
        run { [self] in
            try await account.deleteAccount()
            try await forgetAI()
            read()
            go(to: .signUp)
        }
    }

    private static let removeByHand = "Disconnected here. To be sure, remove Nimble in ChatGPT's settings too."

    /// The AI belongs to the person who connected it, so it never carries over to the next account.
    @discardableResult private func forgetAI() async throws -> Bool {
        onConnected()
        return try await hub.disconnect()
    }

    // MARK: Plan

    func startTrial() {
        run { [self] in
            do { open(try await account.checkoutPage(offer)) } catch let known as AccountService.Problem where known == .planExists || known == .teamExists {
                _ = try await account.refreshPlan()
                read()
                if known == .teamExists && !access.isAllowed { throw known }
                return moveOn()
            } catch AccountService.Problem.paymentProblem { open(try await account.billingPage()) }
            waitForCard()
        }
    }

    func manageBilling() { run { [self] in open(try await account.billingPage()) } }

    func openPage(_ name: String, part: String? = nil) {
        var page = URLComponents(url: AppSetup.current.site.appending(path: name), resolvingAgainstBaseURL: false)
        page?.fragment = part
        if let url = page?.url { NSWorkspace.shared.open(url) }
    }

    /// Saves a copy of what Nimble stores about them, wherever they choose.
    func saveData() { run { [self] in saveData(with: try await account.feedback()) } }

    private func saveData(with feedback: Feedback) {
        let choices = Preferences.shared, usage = Usage.thisMonth
        let settings = ["shortcut": choices.shortcut.name, "goal": choices.goal.rawValue, "heardFrom": choices.heardFrom?.rawValue ?? "not said", "work": choices.work?.rawValue ?? "not said", "largerText": choices.isLargeText ? "on" : "off",
                        "pictures": choices.allowsPictures ? "on" : "off", "asksBeforeEveryStep": choices.asksEveryTime ? "on" : "off",
                        "connectedAI": connection?.provider.name ?? "none", "betaTesting": beta?.isOn == true ? "on" : "off"]
        let copy = DataCopy(email: email, plan: plan, settings: settings, aiRepliesThisMonth: usage.requests, aiTokensThisMonth: usage.tokens, feedback: feedback, savedAt: .now)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Nimble data.json"
        guard panel.runModal() == .OK, let place = panel.url else { return }
        do { try copy.file().write(to: place, options: .atomic); problem = ""; note = "Saved." } catch { problem = "That couldn't be saved there. Pick another place." }
    }

    // MARK: Leaving

    /// Saves why, and says whether the half price offer is open to them.
    func leave(because reason: CancelReason?, then show: @escaping (_ hasOffer: Bool) -> Void) {
        run { [self] in show(try await account.leave(.why, reason: reason).hasOffer) }
    }
    func takeOffer() { changePlan(.offer, "Done. Your next 3 payments are half price.") }
    func cancelPlan() {
        let day = (plan?.periodEnd ?? plan?.trialEnd)?.formatted(date: .long, time: .omitted)
        changePlan(.cancel, day.map { "Cancelled. You can use Nimble until \($0)." } ?? "Cancelled.")
    }
    func keepPlan() { changePlan(.keep, "Welcome back. Your plan goes on.") }

    private func changePlan(_ step: AccountService.LeaveStep, _ done: String) {
        run { [self] in
            _ = try await account.leave(step)
            go(to: .settings)
            tab = .plan
            note = done
            Task { // Stripe tells our server a moment later.
                try? await Task.sleep(for: Self.checkEvery)
                if (try? await account.refreshPlan()) != nil { read() }
            }
        }
    }

    // MARK: Review

    /// Asked once, when Nimble has just gone quiet.
    var isReviewDue: Bool { page == .settings && !email.isEmpty && ReviewTime.isDue(commands: Preferences.shared.commandsDone, hasAsked: Preferences.shared.hasAskedReview) }
    func askForReview() { Preferences.shared.hasAskedReview = true; go(to: .review) }
    func send(_ review: Review) {
        run { [self] in
            try await account.send(review)
            go(to: .settings)
            tab = .home
            note = "Thank you!"
        }
    }

    func checkPlan() { run { [self] in try await self.afterLogIn() } }

    /// Moves on by itself once Stripe says the card is in place.
    private func waitForCard() {
        isWaitingForCard = true
        watch?.cancel()
        watch = Task {
            defer { isWaitingForCard = false }
            for _ in 0..<Self.longestCheckout {
                if let checked = try? await account.refreshPlan(), checked.plan != nil {
                    read()
                    if access.isAllowed { NSApplication.shared.activate(); return moveOn() }
                }
                do { try await Task.sleep(for: Self.checkEvery) } catch { return }
            }
        }
    }

    /// Checks quietly now and then, so a cancelled plan is noticed and a paid one never lapses.
    func keepChecking() {
        Task {
            var isLaunch = true
            while !Task.isCancelled {
                if account.savedSession() != nil {
                    do { _ = try await account.refreshPlan(); read() } catch AccountService.Problem.signedOut { moveOn() } catch {}
                }
                await lookForUpdate()
                for _ in 0..<Self.usagePerCheck {
                    do { try await account.sendUsage(isLaunch: isLaunch) } catch { moveOn() } // Only when signed out.
                    isLaunch = false
                    try? await Task.sleep(for: Self.shareUsage)
                }
            }
        }
    }

    // MARK: Nimble's own AI

    /// The website's Download button opens Nimble here. Without an account yet, it waits until setup gets there.
    func openedFromWebsite() {
        wantsAI = true
        read()
        guard !email.isEmpty else { return moveOn() }
        if nextPage() == .settings { go(to: .settings); tab = .ai } else { moveOn() }
        if page == .connect || page == .settings { downloadAI() }
    }

    func downloadAI() {
        wantsAI = false
        problem = ""
        local.start()
        if local.isBusy { Preferences.shared.hasAnsweredAI = true }
    }

    func skipAI() { Preferences.shared.hasAnsweredAI = true; moveOn() }

    /// What to say to someone whose request needs the AI before it has arrived.
    var aiWait: String? {
        switch local.state {
        case .downloading: "Your AI is \(local.percent)% downloaded"
        case .checking: "Your AI is almost ready"
        case .paused: "Your AI’s download is paused"
        case .missing, .ready: nil
        }
    }

    /// Stays out of the way: whatever page they are on, they stay there.
    func useLocal() {
        Task {
            do {
                _ = try await hub.connectNimble()
                onConnected()
                read()
            } catch { problem = (error as? LocalizedError)?.errorDescription ?? "Nimble’s AI couldn’t be turned on." }
        }
    }

    func removeLocal() {
        run { [self] in
            if connection?.provider == .nimble { _ = try await hub.disconnect(); onConnected() }
            await hub.local.stop()
            try local.remove()
            read()
            note = "Removed. You have \(ModelFit.size(local.total)) back."
        }
    }

    // MARK: AI

    func connectChatGPT() {
        run { [self] in
            _ = try await hub.connectChatGPT()
            NSApplication.shared.activate()
            try await afterConnect()
        }
    }

    /// ChatGPT beside Nimble's own AI, which keeps doing everything it can.
    var hasChatGPT: Bool { connection?.provider == .chatGPT || hasHelper }
    var hasHelper: Bool { _ = connection; return hub.helper != nil }

    func dropHelper() {
        run { [self] in
            let isConfirmed = try await hub.dropHelper()
            read()
            note = isConfirmed ? "Disconnected." : Self.removeByHand
        }
    }

    func connect(_ provider: AIProvider, key: String, address: String, model: String) {
        guard let base = provider == .custom ? AIConnection.checkedBase(address) : provider.defaultBase else {
            problem = "Use an address that starts with https://"
            return
        }
        if key.isEmpty && provider != .custom { problem = "Paste your key first."; return }
        run { [self] in
            _ = try await hub.connect(provider, key: key, base: base, model: model)
            try await afterConnect()
        }
    }

    // MARK: Developer mode

    func unlock(_ code: String) {
        run { [self] in
            guard try await hub.unlock(code) else { problem = "That code isn't right."; return }
            read()
            note = "Developer mode is on."
        }
    }

    func lockDeveloper() {
        run { [self] in
            try await hub.lock()
            onConnected()
            moveOn()
        }
    }

    func connectClaude() {
        run { [self] in
            _ = try await hub.connectClaude()
            try await afterConnect()
        }
    }

    private func afterConnect() async throws {
        onConnected()
        if page == .settings { read(); note = "Connected." } else { moveOn() }
        loadModels()
    }

    func loadModels() {
        Task {
            chatGPTEmail = await hub.chatGPT.email ?? ""
            models = (try? await hub.models()) ?? []
        }
    }

    func use(model: String) {
        run { [self] in connection = try await hub.use(model: model) }
    }

    func disconnect() {
        run { [self] in
            let isConfirmed = try await hub.disconnect()
            moveOn()
            if !isConfirmed { note = Self.removeByHand }
        }
    }

    // MARK: Updates

    private func lookForUpdate() async {
        async let regular = regularVersion()
        let early = await checkBeta()
        guard let next = Offer.best(regular: await regular, early: early?.version, current: AppSetup.current.version) else {
            if await regular != nil { update = nil } // Offline says nothing about what is new.
            return
        }
        guard next != update else { return } // Shown already, so don't bring the window back every hour.
        update = next
        onUpdate()
    }

    private func regularVersion() async -> String? {
        let file = AppSetup.current.site.appending(path: "download/version.json")
        guard let (data, status) = try? await Web.send(URLRequest(url: file, timeoutInterval: 15)), status == 200 else { return nil }
        return (try? JSONDecoder().decode(Release.self, from: data))?.version
    }

    /// Nil when nobody is logged in or the server can't be reached. Updates for everyone work without it.
    @discardableResult func checkBeta() async -> EarlyVersion? {
        guard account.savedSession() != nil else { beta = nil; return nil }
        guard let answer = try? await account.early() else { return nil }
        beta = answer
        return answer
    }

    func testEarly(_ isOn: Bool) {
        run { [self] in
            try await account.testEarly(isOn)
            beta = EarlyVersion(isTester: true, isOn: isOn)
            if !isOn, update?.isEarly == true { update = nil }
            Task { await lookForUpdate() }
        }
    }

    func installUpdate() {
        guard !isUpdating, let update else { return }
        isUpdating = true
        updateProblem = ""
        Task {
            defer { isUpdating = false }
            do {
                try await Updater.install(try await file(for: update), newerThan: AppSetup.current.version)
                Permission.reopenNimble()
            } catch { updateProblem = (error as? LocalizedError)?.errorDescription ?? "The update didn't work. Please try again." }
        }
    }

    /// Links to early versions stop working after a few minutes, so each download asks for a new one.
    private func file(for update: Offer) async throws -> URL {
        guard update.isEarly else { return AppSetup.current.site.appending(path: "download/Nimble.dmg") }
        guard let file = try await account.early().file(on: AppSetup.current.server) else { throw Updater.Problem.download }
        return file
    }

    #if NIMBLE_TOOLS
    func pretendUpdate(_ version: String, isEarly: Bool = false) { update = Offer(version: version, isEarly: isEarly) }
    #endif

    func getUpdate() { open(AppSetup.current.site.appending(path: "download/start/")) }

    private func open(_ page: URL) {
        #if NIMBLE_PREVIEW
        note = "This is where Stripe's secure page opens."
        #else
        NSWorkspace.shared.open(page)
        #endif
    }
}
