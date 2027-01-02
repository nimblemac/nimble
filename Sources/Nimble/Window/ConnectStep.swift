import AppKit
import NimbleCore
import SwiftUI

struct ConnectStep: View {
    let model: AppModel
    var body: some View {
        StepPage(title: "Connect your AI", detail: "\(Ideas.whenAI) Everything else works without it.", model: model) {
            AIBenefits().rises(1)
            AIChooser(model: model).rises(2)
        } buttons: { EmptyView() }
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
