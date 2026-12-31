import AppKit
import NimbleCore
import SwiftUI

struct WelcomeStep: View {
    let model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Heading("Say it. It’s done.", size: 64)
            Text("Try it with your own voice first. No account needed yet.").font(Brand.font(18)).foregroundStyle(Brand.dim)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 24) {
                Button("Try it") { model.go(to: .goal) }.buttonStyle(.main).keyboardShortcut(.defaultAction)
                Link("I have an account") { model.go(to: .logIn) }
            }
        }
    }
}

struct GoalStep: View {
    let model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Heading("What should it do for you first?", size: 44)
            VStack(spacing: 10) {
                ForEach(Goal.allCases, id: \.self) { goal in
                    Button { model.choose(goal) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(goal.title).font(Brand.font(18, weight: 560))
                            Text("“\(goal.examples[0])”").font(Brand.font(14)).foregroundStyle(Brand.dim)
                        }
                    }.buttonStyle(Choice())
                }
            }
        }
    }
}

/// A wide, easy target that lights up under the pointer.
private struct Choice: ButtonStyle {
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label.foregroundStyle(Brand.light).multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20).padding(.vertical, 14)
            .background(Brand.bar, in: shape)
            .overlay(shape.strokeBorder(isOver ? AnyShapeStyle(Brand.coral) : AnyShapeStyle(.white.opacity(0.16))))
            .scaleEffect(configuration.isPressed ? 0.985 : 1).contentShape(shape).onHover { isOver = $0 }
            .animation(.easeOut(duration: 0.15), value: isOver)
    }
}

/// The first real win: their own voice opens an app, before any account.
struct PracticeStep: View {
    let model: AppModel
    let controller: Controller

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            Heading(controller.hasPracticed ? "That was you." : "Say “open Notes”.")
            Text(detail).font(Brand.font(17)).foregroundStyle(Brand.dim).fixedSize(horizontal: false, vertical: true)
            if controller.hasPracticed {
                Button("Keep going", action: model.finishPractice).buttonStyle(.main).keyboardShortcut(.defaultAction)
            } else {
                listening
                HStack(spacing: 24) {
                    if controller.mode == .off { Button("Start listening", action: controller.toggleListening).buttonStyle(.main) }
                    Link("Skip this", action: model.finishPractice)
                }
            }
        }
        .onAppear { controller.practice(true) }
        .onDisappear { controller.practice(false) }
    }

    private var detail: String {
        if controller.hasPracticed { return "No clicking. Everything else in Nimble works the same way." }
        return controller.mode == .off ? "Press \(Preferences.shared.shortcut.name), then say it out loud." : "I’m listening. Say it out loud."
    }

    private var listening: some View {
        HStack(spacing: 18) {
            Wave(level: controller.level, bars: 9, height: 46)
            Text(controller.mode == .off ? controller.practiceHint : controller.heard.isEmpty ? controller.practiceHint : "“\(controller.heard)”")
                .font(Brand.font(18, weight: 520)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 22).frame(height: 84).background(Brand.bar, in: .rect(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.white.opacity(0.16)))
    }
}

/// One permission at a time, with the reason said first, just before the Mac asks.
struct PermissionStep: View {
    let model: AppModel
    let item: Permission
    @State private var hasAsked = false

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Heading(item.promise, size: 48)
            Text(item.reason).font(Brand.font(17)).foregroundStyle(Brand.dim).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            if hasAsked && item != .microphone {
                Text("In the window that opened, switch on Nimble under \(item.title).").foregroundStyle(Brand.light)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 24) {
                Button(hasAsked ? "Ask again" : "Allow \(item.title)") { hasAsked = true; Task { await item.ask() } }.buttonStyle(.main)
                if hasAsked && item == .pictures { Link("I switched it on", action: Permission.reopenNimble) }
            }
            if hasAsked && item == .pictures {
                Text("Your Mac needs Nimble to reopen after this one. You’ll come right back here.").font(Brand.font(14)).foregroundStyle(Brand.dim)
                    .fixedSize(horizontal: false, vertical: true)
            }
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
        VStack(alignment: .leading, spacing: 26) {
            Heading("You’re ready.", size: 60)
            Text("Press \(Preferences.shared.shortcut.name) anywhere, then try one of these.").font(Brand.font(17)).foregroundStyle(Brand.dim)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Preferences.shared.goal.examples, id: \.self) { Text("“\($0)”").font(Brand.font(23, weight: 500, width: 112)) }
            }
            Button("Start using Nimble", action: model.finishSetup).buttonStyle(.main).keyboardShortcut(.defaultAction)
        }
    }
}

/// What happens with money and when, so nobody is surprised. One line each, so the whole page fits the smallest window.
struct TrialTimeline: View {
    let offer: PlanOffer
    private var steps: [(String, String)] {
        [("Today", "Everything unlocked. You pay $0."), ("Day 5", "We email you, so you can cancel in time."),
         ("Day 8", "\(offer.price) begins, unless you cancelled.")]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(spacing: 12) {
                    Circle().fill(index == 0 ? Brand.coral : Brand.dim).frame(width: 9, height: 9)
                    Text(step.0).font(Brand.font(15, weight: 580)).frame(width: 50, alignment: .leading)
                    Text(step.1).font(Brand.font(15)).foregroundStyle(Brand.dim)
                }.accessibilityElement(children: .combine)
            }
        }
    }
}
