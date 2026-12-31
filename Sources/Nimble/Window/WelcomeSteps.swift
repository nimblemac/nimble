import AppKit
import NimbleCore
import SwiftUI

struct WelcomeStep: View {
    let model: AppModel
    var body: some View {
        ZStack(alignment: .bottom) {
            if GlassMark.page != nil { GlassMark().accessibilityHidden(true) } else { Glow() }
            VStack(spacing: 0) {
                Text("Use your Mac\nhands-free.").font(Brand.headline).tracking(-1.6).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                Text("Your first \(FreeCommands.limit) commands are free. No card needed.").foregroundStyle(Brand.soft).padding(.top, 14)
                Button("Get started") { model.go(to: .goal) }.buttonStyle(.main).keyboardShortcut(.defaultAction).padding(.top, 22)
                Link("I have an account") { model.go(to: .logIn) }.padding(.top, 14)
            }.padding(.horizontal, 40).padding(.bottom, 36)
        }
    }
}

struct GoalStep: View {
    let model: AppModel
    @State private var picked: Goal? = Preferences.shared.hasGoal ? Preferences.shared.goal : nil
    var body: some View {
        StepPage(title: "What would you like help with?", detail: "Your answers are saved with your account. They help us make Nimble better.", model: model, onBack: { model.go(to: .welcome) }) {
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
        StepPage(title: "Where did you hear about Nimble?", detail: "You can skip this one.", model: model, onBack: { model.go(to: .goal) }) {
            VStack(spacing: 10) {
                ForEach(HeardFrom.allCases, id: \.self) { place in Choice(title: place.title, isPicked: picked == place) { picked = place } }
            }
        } buttons: {
            Link("Skip") { model.heard(from: nil) }
            Button("Next") { model.heard(from: picked) }.buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(picked == nil)
        }
    }
}

struct WorkStep: View {
    let model: AppModel
    @State private var picked = Preferences.shared.work
    var body: some View {
        StepPage(title: "What do you do?", detail: "You can skip this one.", model: model, onBack: { model.go(to: .source) }) {
            VStack(spacing: 10) {
                ForEach(Work.allCases, id: \.self) { item in Choice(title: item.title, isPicked: picked == item) { picked = item } }
            }
        } buttons: {
            Link("Skip") { model.does(nil) }
            Button("Next") { model.does(picked) }.buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(picked == nil)
        }
    }
}

struct TextSizeStep: View {
    let model: AppModel
    @State private var isLarge = Preferences.shared.isLargeText
    var body: some View {
        StepPage(title: "Which text is easier to read?", detail: "You can change it later in the menu.", model: model, onBack: { model.go(to: .work) }) {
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

/// The first real win: their own voice opens an app.
struct PracticeStep: View {
    let model: AppModel
    let controller: Controller

    var body: some View {
        Group { if controller.hasPracticed { FirstWin(model: model) } else { practice } }
        .onAppear { controller.practice(true) }
        .onDisappear { controller.practice(false) }
    }

    private var practice: some View {
        StepPage(title: "Say “open Notes”", detail: controller.mode == .off ? "Press Start listening, then say it out loud." : "I’m listening. Say it out loud.", model: model) {
            Listening(controller: controller)
        } buttons: {
            Link("Skip", action: model.finishPractice)
            if controller.mode == .off { Button("Start listening", action: controller.toggleListening).buttonStyle(.main) }
        }
    }
}

/// Once, for the very first thing that works: the N lights up.
struct FirstWin: View {
    let model: AppModel
    var body: some View {
        ZStack(alignment: .bottom) {
            if GlassMark.page != nil { GlassMark(isShining: true).accessibilityHidden(true) } else { Glow() }
            VStack(spacing: 0) {
                Text("It worked!").font(Brand.headline).tracking(-1.6).accessibilityAddTraits(.isHeader)
                Text("You said it, and your Mac did it.").foregroundStyle(Brand.soft).padding(.top, 14)
                Button("Next", action: model.finishPractice).buttonStyle(.main).keyboardShortcut(.defaultAction).padding(.top, 22)
            }.padding(.horizontal, 40).padding(.bottom, 64)
        }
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
        }.padding(.horizontal, 20).frame(minHeight: 80).background(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)))
    }
}

/// What to say, sorted by what it's for. Two columns of small glass cards, so nothing is a long list.
struct IdeaList: View {
    var narrowest = 250.0
    var withAI = "With your AI"
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: narrowest), spacing: 14, alignment: .top)], spacing: 14) {
            ForEach(Ideas.instant) { group in IdeaCard(icon: group.icon, title: group.title, phrases: group.phrases) }
            IdeaCard(icon: "sparkles", title: withAI, phrases: Array(Ideas.needsAI.prefix(3)))
        }
    }
}

private struct IdeaCard: View {
    let icon: String, title: String, phrases: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Brand.accent).frame(width: 24).accessibilityHidden(true)
                Text(title).font(Brand.strong)
            }.padding(.bottom, 2)
            ForEach(phrases, id: \.self) { Text("“\($0)”").foregroundStyle(Brand.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .topLeading).background(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)))
        .accessibilityElement(children: .combine)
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
