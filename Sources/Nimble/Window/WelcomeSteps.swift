import AppKit
import NimbleCore
import SwiftUI

struct WelcomeStep: View {
    let model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            VStack(spacing: 18) {
                AppIcon().frame(width: 1024, height: 1024).scaleEffect(0.125).frame(width: 128, height: 128).accessibilityHidden(true)
                Heading("Welcome to Nimble")
                Text("Say what you want, and your Mac does it.\nYour first \(FreeCommands.limit) commands are free. No account, no card.")
                    .font(Brand.body).foregroundStyle(Brand.soft).lineSpacing(4).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Button("Get started") { model.go(to: .goal) }.buttonStyle(.main).keyboardShortcut(.defaultAction).padding(.top, 12)
                Link("I have an account") { model.go(to: .logIn) }
            }
            Spacer()
        }.padding(40).frame(maxWidth: .infinity)
    }
}

struct GoalStep: View {
    let model: AppModel
    @State private var picked: Goal? = Preferences.shared.hasGoal ? Preferences.shared.goal : nil
    var body: some View {
        StepPage(title: "What would you like help with?", model: model, onBack: { model.go(to: .welcome) }) {
            VStack(spacing: 10) {
                ForEach(Goal.allCases, id: \.self) { goal in
                    Choice(title: goal.title, detail: "“\(goal.examples[0])”", isPicked: picked == goal) { picked = goal }
                }
            }
        } buttons: {
            Button("Next") { if let picked { model.choose(picked) } }.buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(picked == nil)
        }
    }
}

struct SourceStep: View {
    let model: AppModel
    @State private var picked = Preferences.shared.heardFrom
    var body: some View {
        StepPage(title: "Where did you hear about Nimble?", detail: "It’s saved with your account if you make one.", model: model, onBack: { model.go(to: .goal) }) {
            VStack(spacing: 10) {
                ForEach(HeardFrom.allCases, id: \.self) { place in Choice(title: place.title, isPicked: picked == place) { picked = place } }
            }
        } buttons: {
            Link("Skip") { model.heard(from: nil) }
            Button("Next") { model.heard(from: picked) }.buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(picked == nil)
        }
    }
}

struct TextSizeStep: View {
    let model: AppModel
    @State private var isLarge = Preferences.shared.isLargeText
    var body: some View {
        StepPage(title: "Which text is easier to read?", detail: "You can change it later in Settings.", model: model, onBack: { model.go(to: .source) }) {
            VStack(spacing: 10) {
                option("Normal text", size: 17, isLargeOption: false)
                option("Larger text", size: 24, isLargeOption: true)
            }
        } buttons: {
            Button("Next") { model.choose(isLargeText: isLarge) }.buttonStyle(.main).keyboardShortcut(.defaultAction)
        }
    }
    private func option(_ title: String, size: Double, isLargeOption: Bool) -> some View {
        Choice(title: title, isPicked: isLarge == isLargeOption) { isLarge = isLargeOption }
            .overlay(alignment: .trailing) { Text("Aa").font(.system(size: size + 6)).padding(.trailing, 20).accessibilityHidden(true) }
    }
}

/// The first real win: their own voice opens an app, before any account.
struct PracticeStep: View {
    let model: AppModel
    let controller: Controller

    var body: some View {
        StepPage(title: controller.hasPracticed ? "It worked." : "Say “open Notes”", detail: detail, model: model) {
            if !controller.hasPracticed { Listening(controller: controller) }
        } buttons: {
            if controller.hasPracticed {
                Button("Next", action: model.finishPractice).buttonStyle(.main).keyboardShortcut(.defaultAction)
            } else {
                Link("Skip", action: model.finishPractice)
                if controller.mode == .off { Button("Start listening", action: controller.toggleListening).buttonStyle(.main) }
            }
        }
        .onAppear { controller.practice(true) }
        .onDisappear { controller.practice(false) }
    }

    private var detail: String {
        if controller.hasPracticed { return "You said it, and your Mac did it. Everything in Nimble works like that." }
        return controller.mode == .off ? "Press Start listening, then say it out loud." : "I’m listening. Say it out loud."
    }
}

/// Shows that it hears them, and what it heard.
private struct Listening: View {
    let controller: Controller
    var body: some View {
        HStack(spacing: 18) {
            Wave(level: controller.level, bars: 9, height: 40)
            Text(controller.mode == .off || controller.heard.isEmpty ? controller.practiceHint : "“\(controller.heard)”")
                .font(Brand.strong).lineLimit(3).frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 20).frame(minHeight: 80).background(Brand.card, in: .rect(cornerRadius: 11, style: .continuous))
    }
}

/// Ten real commands without an account, a card or an AI.
struct TryOutStep: View {
    let model: AppModel
    let controller: Controller
    var body: some View {
        let free = Preferences.shared.free
        StepPage(title: free.used == 0 ? "\(FreeCommands.limit) free commands" : "\(free.left) free \(free.left == 1 ? "command" : "commands") left",
                 detail: "Press \(Preferences.shared.shortcut.name) and say one of these. None of them use AI.", model: model) {
            HStack(spacing: 7) {
                ForEach(0..<FreeCommands.limit, id: \.self) { Capsule().fill($0 < free.used ? Brand.accent : Brand.shade.opacity(0.18)).frame(height: 8) }
            }.accessibilityElement().accessibilityLabel("\(free.used) of \(FreeCommands.limit) free commands used")
            IdeaList()
        } buttons: {
            Link("I’ve tried enough", action: model.finishFree)
            Button(controller.mode == .off ? "Start listening" : "Stop listening", action: controller.toggleListening).buttonStyle(.main)
        }
        .onAppear(perform: model.onFinish) // The bar shows what it heard.
    }
}

/// What to say, sorted by what it's for.
struct IdeaList: View {
    var body: some View {
        Card {
            ForEach(Ideas.instant) { group in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    Image(systemName: group.icon).font(Brand.body).foregroundStyle(Brand.accent).frame(width: 26).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.title).font(Brand.strong)
                        Text(group.phrases.map { "“\($0)”" }.joined(separator: "   ")).font(Brand.body).foregroundStyle(Brand.soft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.horizontal, 16).padding(.vertical, 12).accessibilityElement(children: .combine)
            }
        }
    }
}

/// One permission at a time, with the reason said first, just before the Mac asks.
struct PermissionStep: View {
    let model: AppModel
    let item: Permission
    @State private var hasAsked = false

    var body: some View {
        StepPage(title: item.promise, detail: item.reason, model: model) {
            if hasAsked && item != .microphone {
                Card {
                    Row("1. A window opened", "Your Mac asks if Nimble may use \(item.title).")
                    Row("2. Switch on Nimble", "It’s in the list under \(item.title).")
                    if item == .pictures { Row("3. Come back here", "Your Mac needs Nimble to reopen after this one.") }
                }
            }
        } buttons: {
            if hasAsked && item == .pictures { Link("I switched it on", action: Permission.reopenNimble) }
            Button(hasAsked ? "Ask again" : "Allow \(item.title)") { hasAsked = true; Task { await item.ask() } }.buttonStyle(.main).keyboardShortcut(.defaultAction)
        }
        .task { // Moves on by itself as soon as it's allowed.
            while !Task.isCancelled {
                if item.isAllowed { NSApplication.shared.activate(); return model.moveOn() }
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }
}

struct ReadyStep: View {
    let model: AppModel
    var body: some View {
        StepPage(title: "You’re ready", detail: "Press \(Preferences.shared.shortcut.name) anywhere, then say what you want. For example:", model: model) {
            Card { ForEach(Preferences.shared.goal.examples, id: \.self) { Row("“\($0)”") } }
        } buttons: {
            Button("Start using Nimble", action: model.finishSetup).buttonStyle(.main).keyboardShortcut(.defaultAction)
        }
    }
}
