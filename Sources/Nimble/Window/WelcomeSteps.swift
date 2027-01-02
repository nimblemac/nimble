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
                Button("Get started") { model.start() }.buttonStyle(.main).keyboardShortcut(.defaultAction).padding(.top, 22)
                Link("I have an account") { model.go(to: .logIn) }.padding(.top, 14)
            }.padding(.horizontal, 40).padding(.bottom, 36)
        }
    }
}

// Picking an answer moves on by itself, so there is one click per question.
struct GoalStep: View {
    let model: AppModel
    @State private var picked: Goal?
    var body: some View {
        StepPage(title: "What would you like help with?", detail: "Your answers are saved with your account. They help us make Nimble better.", model: model) {
            VStack(spacing: 10) {
                ForEach(Array(Goal.allCases.enumerated()), id: \.element) { place, goal in
                    Choice(title: goal.title, detail: "“\(goal.examples[0])”", icon: goal.icon, isPicked: picked == goal) { picked = goal; model.pick { model.choose(goal) } }.rises(place)
                }
            }
        } buttons: { EmptyView() }
    }
}

struct SourceStep: View {
    let model: AppModel
    @State private var picked = Preferences.shared.heardFrom
    var body: some View {
        StepPage(title: "Where did you hear about Nimble?", model: model, onBack: { model.go(to: .goal) }) {
            VStack(spacing: 10) {
                ForEach(Array(HeardFrom.allCases.enumerated()), id: \.element) { index, place in
                    Choice(title: place.title, icon: place.icon, isPicked: picked == place) { picked = place; model.pick { model.heard(from: place) } }.rises(index)
                }
            }
        } buttons: { Link("Skip") { model.heard(from: nil) } }
    }
}

struct WorkStep: View {
    let model: AppModel
    @State private var picked = Preferences.shared.work
    var body: some View {
        StepPage(title: "What do you do?", model: model, onBack: { model.go(to: .source) }) {
            VStack(spacing: 10) {
                ForEach(Array(Work.allCases.enumerated()), id: \.element) { place, item in
                    Choice(title: item.title, icon: item.icon, isPicked: picked == item) { picked = item; model.pick { model.does(item) } }.rises(place)
                }
            }
        } buttons: { Link("Skip") { model.does(nil) } }
    }
}

struct TextSizeStep: View {
    let model: AppModel
    @State private var isLarge: Bool?
    var body: some View {
        StepPage(title: "Which text is easier to read?", detail: "You can change it later in the menu.", model: model, onBack: { model.go(to: .work) }) {
            VStack(spacing: 10) {
                option("Normal text", size: 17, icon: "textformat.size.smaller", isLargeOption: false).rises()
                option("Larger text", size: 24, icon: "textformat.size.larger", isLargeOption: true).rises(1)
            }
        } buttons: { EmptyView() }
    }
    private func option(_ title: String, size: Double, icon: String, isLargeOption: Bool) -> some View {
        Choice(title: title, icon: icon, font: Brand.font(size, weight: 560), isPicked: isLarge == isLargeOption) {
            isLarge = isLargeOption
            model.pick { model.choose(isLargeText: isLargeOption) }
        }
    }
}

private extension Goal {
    var icon: String {
        switch self {
        case .everyday: "macwindow"
        case .booking: "cart"
        case .messages: "envelope"
        case .fun: "music.note"
        }
    }
}

private extension HeardFrom {
    var icon: String {
        switch self {
        case .tiktok: "play.rectangle"
        case .friend: "person.2"
        case .search: "magnifyingglass"
        case .video: "play.tv"
        case .other: "ellipsis"
        }
    }
}

private extension Work {
    var icon: String {
        switch self {
        case .work: "briefcase"
        case .study: "book"
        case .retired: "sun.max"
        case .other: "ellipsis"
        }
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
                Image(systemName: "checkmark.circle.fill").font(.system(size: 34)).foregroundStyle(Brand.accent).accessibilityHidden(true).rises().padding(.bottom, 10)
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
            ForEach(Array(Ideas.instant.enumerated()), id: \.element.id) { place, group in IdeaCard(icon: group.icon, title: group.title, phrases: group.phrases).rises(place + 1) }
            IdeaCard(icon: "sparkles", title: withAI, phrases: Array(Ideas.needsAI.prefix(3))).rises(Ideas.instant.count + 1)
        }
    }
}

private struct IdeaCard: View {
    let icon: String, title: String, phrases: [String]
    @State private var isOver = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(Brand.accent).frame(width: 24).accessibilityHidden(true)
                Text(title).font(Brand.strong)
            }.padding(.bottom, 2)
            ForEach(phrases, id: \.self) { Text("“\($0)”").foregroundStyle(Brand.soft).fixedSize(horizontal: false, vertical: true) }
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .topLeading).background(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), isLifted: isOver))
        .offset(y: isOver ? -3 : 0).onHover { isOver = $0 }.animation(Motion.spring, value: isOver)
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
            if item == .microphone && model.email.isEmpty { Link("Not now", action: model.finishPractice) } // They can still look around first.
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
