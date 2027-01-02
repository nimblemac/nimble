import NimbleCore
import SwiftUI

/// One page at a time. The menu in the bar moves between them.
struct SettingsView: View {
    @Bindable var model: AppModel
    let controller: Controller
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        Group { page(model.tab) }.animation(isCalm ? nil : Motion.page, value: model.tab)
    }

    @ViewBuilder private func page(_ tab: AppModel.Tab) -> some View {
        if tab == .home { HomePage(model: model, controller: controller) } else {
            ZStack(alignment: .top) {
                Glow()
                ScrollView {
                    VStack(alignment: .leading, spacing: 26) {
                        Heading(model.tab.rawValue)
                        page
                        Message(model: model)
                    }
                    .frame(maxWidth: 620, alignment: .leading).frame(maxWidth: .infinity).padding(.horizontal, 40).padding(.top, 26).padding(.bottom, 44)
                }.id(model.tab).transition(Motion.turn(isCalm)).padding(.top, TopBar.height)
            }
        }
    }

    @ViewBuilder private var page: some View {
        switch model.tab {
        case .home: EmptyView()
        case .ideas:
            Detail("Everything here runs on your Mac at once. Only the last card uses AI.")
            IdeaList()
        case .ai: if model.freeLeft == nil { AIPage(model: model) } else { AILater(model: model) }
        case .voice: VoicePage(controller: controller)
        case .privacy: PrivacyPage(model: model)
        case .plan: PlanPage(model: model)
        case .developer: DeveloperPage(model: model)
        }
    }
}

/// Before the plan has started, there is nothing to connect yet.
private struct AILater: View {
    let model: AppModel
    var body: some View {
        Detail("\(Ideas.whenAI) It starts working with your free week.")
        AIBenefits()
        LocalAICard(model: model)
        Button("Start my free week") { model.go(to: .plan) }.buttonStyle(.quiet)
    }
}

private struct AIPage: View {
    @Bindable var model: AppModel
    @State private var isPickingOther = false
    private static let usagePage = URL(string: "https://chatgpt.com/settings/usage")!

    var body: some View {
        if model.connection?.provider == .nimble {
            Card {
                Row("Nimble’s AI", "Runs on this Mac. What it reads stays here.") { Label("On", systemImage: "checkmark").font(Brand.strong) }
                Row("Space on this Mac", ModelFit.size(model.local.total)) { Button("Remove", action: model.removeLocal).buttonStyle(.quiet).disabled(model.isBusy) }
                if AppSetup.current.hasChatGPT {
                    Row("ChatGPT for the hard ones", "When Nimble’s AI gets stuck, ChatGPT takes over. What’s on your screen then goes to ChatGPT.") {
                        if model.hasHelper { Button("Disconnect", action: model.dropHelper).buttonStyle(.quiet).disabled(model.isBusy) } else {
                            HStack(spacing: 18) {
                                if model.isBusy { Link("Cancel", action: model.cancel) }
                                Button("Connect", action: model.connectChatGPT).buttonStyle(.quiet).disabled(model.isBusy)
                            }
                        }
                    }
                }
            }
            if !model.hasHelper { another }
        } else if let connection = model.connection {
            Card {
                Row(connection.provider == .chatGPT ? "Using ChatGPT plan" : connection.provider.name,
                    connection.provider == .chatGPT ? model.chatGPTEmail : connection.provider == .claudeCode ? "Signed in on this Mac" : "Using your own API key") {
                    HStack(spacing: 18) {
                        if connection.provider == .chatGPT { Link("Manage usage") { NSWorkspace.shared.open(Self.usagePage) } }
                        Button("Disconnect", action: model.disconnect).buttonStyle(.quiet).disabled(model.isBusy)
                    }
                }
                if connection.provider != .chatGPT, AppSetup.current.hasChatGPT {
                    Row("ChatGPT", "Use the plan you already have.") {
                        HStack(spacing: 18) {
                            if model.isBusy { Link("Cancel", action: model.cancel) }
                            Button("Switch to ChatGPT", action: model.connectChatGPT).buttonStyle(.quiet).disabled(model.isBusy)
                        }
                    }
                }
                if model.local.state == .ready { Row("Nimble’s AI", "Runs on this Mac, with no limits to keep an eye on.") { Button("Switch", action: model.useLocal).buttonStyle(.quiet) } }
                if connection.provider != .claudeCode, model.isDeveloper {
                    Row("Your Claude", "Only you see this.") {
                        Button("Switch to Claude", action: model.connectClaude).buttonStyle(.quiet).disabled(model.isBusy)
                    }
                }
                Row("Model", "Smaller models answer faster.") {
                    Picker("Model", selection: Binding(get: { connection.model }, set: model.use(model:))) {
                        if !model.models.contains(where: { $0.id == connection.model }) { Text(connection.model).tag(connection.model) }
                        ForEach(model.models) { Text($0.name).tag($0.id) }
                    }.labelsHidden().frame(maxWidth: 240, alignment: .trailing)
                }
            }
            .onAppear(perform: model.loadModels)
            .alert("You're using your ChatGPT plan", isPresented: planNote) { Button("Got it") {} } message: {
                Text("Requests in Nimble count toward your ChatGPT plan. You can manage this in ChatGPT's settings.")
            }
            if model.local.state != .ready, model.local.misfit != .memory { Heading("Nimble’s AI"); LocalAICard(model: model) }
        } else {
            Detail("\(Ideas.whenAI) Everything else works without it.")
            AIBenefits()
            if model.local.misfit == .memory { Detail(ModelFit.Problem.memory.text); AIChooser(model: model).frame(maxWidth: 430, alignment: .leading) } else {
                LocalAICard(model: model)
                another
            }
        }
    }

    @ViewBuilder private var another: some View {
        if isPickingOther { AIChooser(model: model).frame(maxWidth: 430, alignment: .leading) } else { Link("Use another AI") { isPickingOther = true } }
    }

    private var planNote: Binding<Bool> {
        Binding(get: { model.connection?.provider == .chatGPT && !Preferences.shared.hasSeenPlanNote },
                set: { if !$0 { Preferences.shared.hasSeenPlanNote = true } })
    }
}

private struct VoicePage: View {
    let controller: Controller
    @Bindable private var choices = Preferences.shared

    var body: some View {
        Card {
            Row("Start talking", "Press once to talk, again to stop.") { ShortcutPicker() }
            Row("Stop everything", "Works anytime.") { Text("Option + Escape").foregroundStyle(Brand.soft) }
            Row("Microphone") {
                Picker("Microphone", selection: $choices.microphone) {
                    Text("Your Mac's choice").tag("")
                    ForEach(Preferences.microphones, id: \.uniqueID) { Text($0.localizedName).tag($0.uniqueID) }
                }.labelsHidden().frame(maxWidth: 240, alignment: .trailing)
            }
            Row("Ignore this Mac's own sound", "While something plays, start with “Nimble”. Your Mac asks you to allow this once.") {
                Toggle("Ignore this Mac's own sound", isOn: $choices.ignoresOwnSound).labelsHidden().toggleStyle(.switch)
            }
            Row("Larger text", "Makes all of Nimble easier to read.") { Toggle("Larger text", isOn: $choices.isLargeText).labelsHidden().toggleStyle(.switch) }
            Row("Sounds", "A quiet sound when Nimble listens and when it’s done.") { Toggle("Sounds", isOn: $choices.hasSounds).labelsHidden().toggleStyle(.switch) }
            StartUpRow()
            if Notch.current != nil {
                Row("Live in the notch", "Turn off to keep the bar near the bottom.") {
                    Toggle("Live in the notch", isOn: $choices.usesNotch).labelsHidden().toggleStyle(.switch)
                }
            }
            Row("Test your voice", controller.isTestingVoice ? (controller.heard.isEmpty ? "Say anything. Nothing will happen." : "“\(controller.heard)”") : "See what Nimble hears.") {
                Button(controller.isTestingVoice ? "Stop" : "Test") { controller.testVoice(!controller.isTestingVoice) }.buttonStyle(.quiet)
            }
        }
        .onChange(of: choices.microphone) { controller.microphoneChanged() }
        .onChange(of: choices.ignoresOwnSound) { controller.microphoneChanged() }
        .onDisappear { if controller.isTestingVoice { controller.testVoice(false) } }
    }
}

private struct StartUpRow: View {
    @State private var isOn = StartUp.isOn
    @State private var hasFailed = false
    var body: some View {
        Row("Open when your Mac starts", hasFailed ? StartUp.problem : "So the shortcut always works.") {
            Toggle("Open when your Mac starts", isOn: Binding(get: { isOn }, set: { hasFailed = !StartUp.set($0); isOn = StartUp.isOn })).labelsHidden().toggleStyle(.switch)
        }
    }
}

/// Click, then press the new keys.
private struct ShortcutPicker: View {
    @State private var monitor: Any?
    @State private var problem = ""
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Button(monitor == nil ? Preferences.shared.shortcut.name : "Press new keys…") { monitor == nil ? listen() : finish() }
                .buttonStyle(.quiet).accessibilityLabel("Change shortcut, now \(Preferences.shared.shortcut.name)")
            if !problem.isEmpty { Text(problem).font(Brand.small).foregroundStyle(Brand.problem) }
        }.onDisappear(perform: finish)
    }

    private func listen() {
        problem = ""
        HotKeys.pauseTalk()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let new = Shortcut(event) else { problem = "Include Option, Control or Command."; return nil }
            finish()
            if !Preferences.shared.use(new) { problem = "Another app uses that one." }
            return nil
        }
    }

    private func finish() {
        guard let monitor else { return }
        NSEvent.removeMonitor(monitor)
        self.monitor = nil
        _ = HotKeys.setTalk(Preferences.shared.shortcut)
    }
}

private struct PrivacyPage: View {
    let model: AppModel
    @State private var allowed: Set<Permission> = []
    @Bindable private var choices = Preferences.shared
    var body: some View {
        Card {
            Row("Payments and personal details", "Nimble asks before it pays, books, or shares contact details you didn't say.") { Text("Always asks").foregroundStyle(Brand.soft) }
            Row("Ask before every step", "Slower. You say yes to each click and each thing typed.") { Toggle("Ask before every step", isOn: $choices.asksEveryTime).labelsHidden().toggleStyle(.switch) }
            Row("Pictures of the front window", "For games and images. Only sent when buttons and text aren't enough.") {
                Toggle("Pictures of the front window", isOn: $choices.allowsPictures).labelsHidden().toggleStyle(.switch)
            }
            Row("What leaves this Mac", model.connection?.provider == .nimble ? "Nimble’s AI runs on this Mac, so your words and your screen stay here. Your voice never leaves either." : "For harder requests, your AI gets your words, plus the buttons and text on screen. Your voice never leaves. Nimble's server gets neither.")
            Row("Cards and passwords", "Nimble won't type into fields it recognizes as private.") { Text("Never").foregroundStyle(Brand.soft) }
            PermissionRows(allowed: $allowed)
        }
    }
}

/// Locked for everyone who doesn't have the code.
private struct DeveloperPage: View {
    let model: AppModel
    @State private var code = ""
    var body: some View {
        if model.isDeveloper {
            Card {
                Row("Your Claude", "Uses the Claude account signed in on this Mac.") {
                    if model.connection?.provider == .claudeCode {
                        Label("Connected", systemImage: "checkmark").font(Brand.strong)
                    } else { Button(model.isBusy ? "Connecting…" : "Connect", action: model.connectClaude).buttonStyle(.quiet).disabled(model.isBusy) }
                }
                Row("Developer mode", "On for this Mac.") { Button("Turn off", action: model.lockDeveloper).buttonStyle(.quiet).disabled(model.isBusy) }
            }
        } else {
            VStack(alignment: .leading, spacing: 24) {
                Field(label: "Developer code", text: $code, isSecret: true, onSubmit: go)
                NextButton(title: "Turn on", model: model, action: go)
            }.frame(maxWidth: 430, alignment: .leading)
        }
    }
    private func go() { model.unlock(code); code = "" }
}

private struct PlanPage: View {
    let model: AppModel
    @State private var isDeleting = false
    var body: some View {
        let usage = Usage.thisMonth
        Card {
            Row(status, detail) {
                if model.freeLeft != nil { Button("Start my free week") { model.go(to: .plan) }.buttonStyle(.quiet) }
                else if model.access != .free && !isMember && !isGift { Button("Manage plan", action: model.manageBilling).buttonStyle(.quiet).disabled(model.isBusy) }
            }
            if canLeave {
                if model.plan?.isEnding == true {
                    Row("Changed your mind?", "Your plan goes on as before.") { Button("Keep my plan", action: model.keepPlan).buttonStyle(.quiet).disabled(model.isBusy) }
                } else {
                    Row("Cancel plan", "Takes a few seconds.") { Button("Cancel") { model.go(to: .leave) }.buttonStyle(.quiet).disabled(model.isBusy) }
                }
            }
            Row("This month", "Counted on this Mac.") {
                VStack(alignment: .trailing, spacing: 4) {
                    Text("\(usage.requests.formatted()) AI replies\n\(usage.tokens.formatted(.number.notation(.compactName))) tokens")
                        .font(Brand.strong).multilineTextAlignment(.trailing)
                    Link("See it on nimblemac.com") { model.openPage("account/") }.font(Brand.small)
                }
            }
            Row("Beta testing", model.beta?.isOn == true ? "You get new versions before everyone else." : "Get new versions before everyone else.") {
                if model.beta?.isTester == true {
                    Toggle("Beta testing", isOn: Binding(get: { model.beta?.isOn == true }, set: model.testEarly)).labelsHidden().toggleStyle(.switch).disabled(model.isBusy)
                } else { Button("Join") { model.openPage("account/", part: "beta") }.buttonStyle(.quiet) }
            }
            Row("The small print") {
                HStack(spacing: 18) { Link("Terms") { model.openPage("terms.html") }; Link("Privacy") { model.openPage("privacy.html") } }
            }
            Row(model.email, "Your Nimble account") { Button("Log out", action: model.logOut).buttonStyle(.quiet).disabled(model.isBusy) }
            Row("Your data", "Save a copy of what Nimble stores about you.") { Button("Save a copy", action: model.saveData).buttonStyle(.quiet).disabled(model.isBusy) }
            Row("Delete account", "Ends your plan now and erases your account.") {
                Button("Delete") { isDeleting = true }.buttonStyle(.quiet).disabled(model.isBusy)
            }
        }
        .task { await model.checkBeta() }
        // They join on the website, so look again when they come back.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in Task { await model.checkBeta() } }
        .alert("Delete your account?", isPresented: $isDeleting) {
            Button("Delete", role: .destructive, action: model.deleteAccount)
            Button("Cancel", role: .cancel) {}
        } message: { Text(warning) }
    }
    /// Only someone who has a running plan of their own.
    private var canLeave: Bool {
        guard !isMember, !isGift, let status = model.plan?.status else { return false }
        return ["trialing", "active", "past_due"].contains(status)
    }
    private var offer: PlanOffer { model.plan?.offer ?? .monthly }
    private var isGift: Bool { model.plan?.isGift == true && model.access == .paid }
    private var isMember: Bool { model.plan?.isMember == true }
    private var warning: String {
        if isMember { return "Your company's plan stays. This can't be undone." }
        if isGift { return "The rest of your gift goes with it. This can't be undone." }
        return (offer == .team ? "The plan ends right away for your whole team" : "Your plan ends right away") + ". This can't be undone. In the EU you can ask for your money back within 14 days of starting, at nimblemac.com/withdraw."
    }
    private var status: String {
        switch model.access {
        case _ where isMember: "Your company's team plan"
        case _ where isGift: "Your gift"
        case .trial(let days): days == 1 ? "1 day left in your trial" : "\(days) days left in your trial"
        case .paid: offer == .team ? "Team plan" : offer.price
        case .free: "Free account"
        case .paymentFailed: "Your payment didn't go through"
        default: "\(model.freeLeft ?? 0) free commands left"
        }
    }
    private var detail: String {
        let day = (model.plan?.periodEnd ?? model.plan?.trialEnd)?.formatted(date: .long, time: .omitted)
        if isMember { return "Your company pays for it." }
        if isGift, let day { return "Nimble is yours until \(day). It doesn't renew." }
        if model.access == .paymentFailed { return "Update your card to keep Nimble." }
        if model.access == .free { return "You never pay for Nimble." }
        if model.freeLeft != nil { return "No card needed for these." }
        guard let day else { return "" }
        if model.plan?.isEnding == true { return "Ends \(day)." }
        return model.access == .paid ? "Renews \(day)." : "Then \(offer.price) from \(day)."
    }
}
