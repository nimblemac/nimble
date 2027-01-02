import AppKit
import NimbleCore
import SwiftUI

struct ConnectStep: View {
    let model: AppModel
    @State private var isPickingOther = false
    private var cannotRun: Bool { model.local.misfit == .memory }
    private var showsOther: Bool { isPickingOther || cannotRun }

    var body: some View {
        StepPage(title: showsOther ? "Connect your AI" : model.local.state == .ready ? "Nimble’s AI is ready" : "Get Nimble’s AI",
                 detail: showsOther ? "\(Ideas.whenAI) Everything else works without it." : "For when Nimble has to read, choose or write for you. Nothing to connect, and it runs only on your Mac.", model: model) {
            if showsOther {
                if cannotRun { Detail(ModelFit.Problem.memory.text) }
                AIChooser(model: model).rises(1)
            } else {
                if model.local.state == .missing { AIBenefits().rises(1) } // Once it's on its way, how far it is matters more.
                LocalAICard(model: model).rises(2)
                if model.local.isOnItsWay, AppSetup.current.hasChatGPT { ChatGPTBackup(model: model).rises(3) }
            }
        } buttons: {
            if model.local.isOnItsWay && !showsOther { Button("Continue") { model.moveOn() }.buttonStyle(.main) } else {
                if showsOther, !cannotRun { Link("Use Nimble’s AI") { isPickingOther = false; model.problem = "" } } else if !showsOther { Link("Use another AI") { isPickingOther = true } }
                if !model.access.isAllowed { Link("Not now", action: model.skipAI) }
            }
        }
    }
}

/// The small second choice. Nimble's own AI stays first.
struct ChatGPTBackup: View {
    let model: AppModel
    var body: some View {
        if model.hasChatGPT { Label("ChatGPT helps when it gets stuck", systemImage: "checkmark").font(Brand.small).foregroundStyle(Brand.soft) } else {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 18) {
                    Link("Have ChatGPT? Connect it for the hard ones", action: model.connectChatGPT)
                    if model.isBusy { Link("Cancel", action: model.cancel) }
                }
                Detail("When Nimble’s AI gets stuck, what’s on your screen goes to ChatGPT.")
            }
        }
    }
}

/// One button, then how far it is. The same card in setup and in Settings.
struct LocalAICard: View {
    let model: AppModel
    private var local: LocalModel { model.local }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch local.state {
            case .missing:
                Button { model.downloadAI() } label: { Label("Download · \(ModelFit.size(local.total))", systemImage: "arrow.down").frame(maxWidth: .infinity) }.buttonStyle(.main)
                Text("About 6 minutes on fast internet. You can use Nimble meanwhile.").font(Brand.small).foregroundStyle(Brand.soft).frame(maxWidth: .infinity)
            case .downloading, .paused, .checking: progress
            case .ready: Label("Nimble’s AI is ready", systemImage: "checkmark.circle.fill").font(Brand.strong).foregroundStyle(Brand.accent)
            }
            if !local.problem.isEmpty {
                Label(local.problem, systemImage: "exclamationmark.triangle.fill").font(Brand.strong).foregroundStyle(Brand.problem).fixedSize(horizontal: false, vertical: true)
            }
        }
        .onAppear(perform: local.look)
    }

    private var progress: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("\(local.percent)%").font(Brand.headline).tracking(-1.6).monospacedDigit()
                Spacer()
                if local.state == .downloading { Button("Pause", action: local.pause).buttonStyle(.quiet) }
                if local.state == .paused { Button("Continue download", action: model.downloadAI).buttonStyle(.quiet) }
            }
            DownloadBar(local: local)
            Text(local.state == .paused ? "Paused · \(local.amount)" : local.amount).font(Brand.small).foregroundStyle(Brand.soft).monospacedDigit()
        }
        .padding(22).background(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)))
    }
}

/// On the home page, so nobody has to go looking for how far it is. It says so once it's ready, then goes with the next visit.
struct DownloadCard: View {
    let model: AppModel
    private var local: LocalModel { model.local }
    var body: some View {
        if local.isBusy || local.state == .paused || local.hasJustArrived {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    Text(local.state == .ready ? "Nimble’s AI is ready" : "Nimble’s AI").font(Brand.strong)
                    Spacer()
                    if local.state == .downloading { Button("Pause", action: local.pause).buttonStyle(.quiet) }
                    if local.state == .paused { Button("Continue download", action: model.downloadAI).buttonStyle(.quiet) }
                    if local.state != .ready { Text("\(local.percent)%").font(Brand.title).tracking(-1).monospacedDigit() }
                }
                if local.state == .ready { Text("It can now read, choose and write for you.").font(Brand.small).foregroundStyle(Brand.soft) } else {
                    DownloadBar(local: local)
                    Text(local.problem.isEmpty ? (local.state == .paused ? "Paused · \(local.amount)" : local.amount) : local.problem)
                        .font(Brand.small).foregroundStyle(local.problem.isEmpty ? Brand.soft : Brand.problem).monospacedDigit().fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(22).background(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous)))
            .onDisappear { local.hasJustArrived = false }
        }
    }
}

/// In the top bar on every other page. A ring that fills up, and the number.
struct DownloadPill: View {
    let model: AppModel
    private var isShownBelow: Bool { model.page == .connect || (model.page == .settings && [.home, .ai].contains(model.tab)) }
    var body: some View {
        if model.local.isBusy || model.local.state == .paused, !isShownBelow {
            HStack(spacing: 9) {
                ZStack {
                    Circle().stroke(Brand.shade.opacity(0.16), lineWidth: 3)
                    Circle().trim(from: 0, to: model.local.share).stroke(Brand.accent, style: .init(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                }.frame(width: 16, height: 16)
                Text(model.local.state == .paused ? "AI paused at \(model.local.percent)%" : "AI \(model.local.percent)%").font(Brand.small).monospacedDigit()
            }
            .padding(.horizontal, 14).frame(height: 34).background(Glass(shape: Capsule()))
            .accessibilityElement(children: .ignore).accessibilityLabel("Nimble’s AI, \(model.local.percent) percent downloaded")
        }
    }
}

private struct DownloadBar: View {
    let local: LocalModel
    @Environment(\.accessibilityReduceMotion) private var isCalm
    var body: some View {
        Capsule().fill(Brand.shade.opacity(0.14)).frame(height: 10)
            .overlay(alignment: .leading) { GeometryReader { area in Capsule().fill(Brand.accent).frame(width: max(10, area.size.width * local.share)) } }
            .animation(isCalm ? nil : .smooth(duration: 0.6), value: local.share)
            .accessibilityElement().accessibilityLabel("Download").accessibilityValue("\(local.percent) percent")
    }
}

/// What changes once an AI is connected, each with something to say.
struct AIBenefits: View {
    var body: some View {
        Card {
            ForEach(Ideas.withAI) { group in
                HStack(spacing: 14) {
                    Image(systemName: group.icon).font(.system(size: 16, weight: .medium)).foregroundStyle(Brand.accent)
                        .frame(width: 36, height: 36).background(Brand.mint.opacity(0.2), in: .rect(cornerRadius: 12, style: .continuous)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(group.title).font(Brand.strong)
                        Text("“\(group.phrases[0])”").font(Brand.small).foregroundStyle(Brand.soft)
                    }
                }.padding(.horizontal, 18).padding(.vertical, 11).accessibilityElement(children: .combine)
            }
        }
    }
}

/// ChatGPT first, or a key from any other service.
struct AIChooser: View {
    let model: AppModel
    @State private var isUsingKey = !AppSetup.current.hasChatGPT
    @State private var provider = AIProvider.openAI
    @State private var key = ""
    @State private var address = ""
    @State private var name = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if isUsingKey { keyForm } else {
                HStack(spacing: 20) {
                    NextButton(title: "Continue with ChatGPT", model: model, action: model.connectChatGPT)
                    if model.isBusy { Link("Cancel", action: model.cancel) }
                }
                Link("Use a key from another AI") { isUsingKey = true; model.problem = "" }
                if model.isDeveloper { Link("Use your Claude", action: model.connectClaude) }
            }
        }
    }

    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 22) {
                ForEach(AIProvider.keyChoices(isDeveloper: model.isDeveloper), id: \.self) { choice in
                    Button { provider = choice; key = ""; model.problem = "" } label: {
                        VStack(spacing: 6) {
                            Text(choice == .custom ? "Other" : choice.name).font(provider == choice ? Brand.strong : Brand.body)
                            Capsule().fill(provider == choice ? Brand.accent : .clear).frame(height: 2)
                        }.fixedSize().foregroundStyle(provider == choice ? Brand.accent : Brand.soft).contentShape(.rect)
                    }.buttonStyle(.plain).accessibilityAddTraits(provider == choice ? .isSelected : [])
                }
            }
            if provider == .custom {
                Field(label: "Address, such as https://api.example.com/v1", text: $address)
                Field(label: "Model name", text: $name)
            }
            Field(label: provider == .custom ? "Key, if it needs one" : "\(provider.name) API key", text: $key, isSecret: true, onSubmit: go)
            HStack(spacing: 20) {
                NextButton(title: "Connect", model: model, action: go)
                if let page = provider.keyPage { Link("Get a key") { NSWorkspace.shared.open(page) } }
                if AppSetup.current.hasChatGPT { Link("Use ChatGPT") { isUsingKey = false; model.problem = "" } }
            }
            Text("Your key stays on this Mac, encrypted. The AI service bills you for what you use.")
                .font(Brand.small).foregroundStyle(Brand.soft).fixedSize(horizontal: false, vertical: true)
        }
    }
    private func go() { model.connect(provider, key: key, address: address, model: name) }
}

/// What the Mac has to allow. Each row turns itself off the list as soon as it is done.
struct PermissionRows: View {
    @Binding var allowed: Set<Permission>
    var onAsk: (Permission) -> Void = { _ in }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Permission.allCases, id: \.self) { item in
                Row(item.title, item.detail) {
                    if allowed.contains(item) {
                        Label("On", systemImage: "checkmark").font(Brand.strong)
                    } else { Button("Allow") { onAsk(item); Task { await item.ask(); check() } }.buttonStyle(.quiet).accessibilityLabel("Allow \(item.title)") }
                }
            }
        }
        .task { while !Task.isCancelled { check(); try? await Task.sleep(for: .seconds(1)) } }
    }
    private func check() { allowed = Set(Permission.allCases.filter(\.isAllowed)) }
}
