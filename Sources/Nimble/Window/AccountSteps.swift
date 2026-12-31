import NimbleCore
import SwiftUI

/// The main button of each step. It says when it is working.
struct NextButton: View {
    let title: String
    let model: AppModel
    let action: () -> Void
    var body: some View {
        Button(model.isBusy ? "One moment…" : title, action: action).buttonStyle(.main).disabled(model.isBusy)
    }
}

struct SignUpStep: View {
    let model: AppModel
    @State private var email = ""
    @State private var password = ""
    @State private var acceptsTerms = false
    @State private var isAdult = false
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Heading("Save your Nimble.")
            Text("Now let it do the rest of your Mac, too.").foregroundStyle(Brand.dim)
            Field(label: "Email", text: $email, kind: .username)
            Field(label: "Password, \(SignUpRules.shortestPassword) characters or more", text: $password, isSecret: true, kind: .newPassword, onSubmit: go)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Toggle("I accept the terms", isOn: $acceptsTerms).toggleStyle(.checkbox)
                    Link("Terms") { model.openPage("terms.html") }.accessibilityLabel("Read the terms")
                    Link("Privacy") { model.openPage("privacy.html") }.accessibilityLabel("Read the privacy policy")
                }
                Toggle("I'm 18 or older", isOn: $isAdult).toggleStyle(.checkbox)
            }.font(Brand.font(15))
            HStack(spacing: 24) {
                NextButton(title: "Continue", model: model, action: go)
                Link("I have an account") { model.go(to: .logIn) }
            }
        }
    }
    private func go() { model.signUp(email, password, acceptsTerms: acceptsTerms, isAdult: isAdult) }
}

struct LogInStep: View {
    let model: AppModel
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Heading("Welcome back.")
            Field(label: "Email", text: $email, kind: .username)
            Field(label: "Password", text: $password, isSecret: true, kind: .password, onSubmit: go)
            HStack(spacing: 24) {
                NextButton(title: "Log in", model: model, action: go)
                Link("Forgot password") { model.go(to: .forgot) }
            }
            Link("Create an account") { model.go(to: .signUp) }
        }
    }
    private func go() { model.logIn(email, password) }
}

struct ForgotStep: View {
    let model: AppModel
    @State private var email = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Heading("New password.")
            Field(label: "Email", text: $email, kind: .username, onSubmit: go)
            HStack(spacing: 24) {
                NextButton(title: "Email me a code", model: model, action: go)
                Link("Back") { model.go(to: .logIn) }
            }
        }
    }
    private func go() { model.forgot(email) }
}

struct CodeStep: View {
    let model: AppModel
    let email: String
    let kind: AccountService.CodeKind
    @State private var code = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Heading("Check your email.")
            Text("We sent 6 digits to \(email).").foregroundStyle(Brand.dim)
            #if NIMBLE_PREVIEW
            Text("Preview copy: no email is sent. Use \(PreviewServer.code).").foregroundStyle(Brand.coral)
            #endif
            Field(label: "Code", text: $code, kind: .oneTimeCode, onSubmit: go)
            HStack(spacing: 24) {
                NextButton(title: "Continue", model: model, action: go)
                Link("Send again") { model.resend(to: email, kind) }
                Link("Back") { model.go(to: kind == .signup ? .signUp : .forgot) }
            }
        }
        .onChange(of: code) { if SignUpRules.cleanCode(code) != nil { go() } }
    }
    private func go() { model.confirm(code, for: email, kind) }
}

struct NewPasswordStep: View {
    let model: AppModel
    @State private var password = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            Heading("Pick a new password.")
            Field(label: "Password, \(SignUpRules.shortestPassword) characters or more", text: $password, isSecret: true, kind: .newPassword, onSubmit: go)
            NextButton(title: "Save", model: model, action: go)
        }
    }
    private func go() { model.setPassword(password) }
}

/// Yearly and monthly side by side. Yearly is picked first and stands out. Companies go to a page to book a meeting.
private struct OfferPicker: View {
    @Binding var offer: PlanOffer
    let onTeam: () -> Void
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) { ForEach(PlanOffer.personal, id: \.self, content: card) }
            button(.team, action: onTeam) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(PlanOffer.team.title).font(Brand.font(15, weight: 560))
                        Text(PlanOffer.team.charged).font(Brand.font(14)).foregroundStyle(Brand.dim)
                    }
                    Spacer(minLength: 6)
                    Text(PlanOffer.team.perMonth).font(Brand.font(15, weight: 560)).fixedSize()
                    Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).accessibilityHidden(true)
                }
            }
        }
    }
    private func card(_ item: PlanOffer) -> some View {
        button(item, action: { offer = item }) {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(item.title).font(Brand.font(15, weight: 560))
                    Spacer(minLength: 6)
                    if let badge = item.badge {
                        Text(badge).font(Brand.font(12, weight: 640)).foregroundStyle(Brand.ink)
                            .padding(.horizontal, 9).padding(.vertical, 3).background(Brand.coral, in: .capsule)
                    }
                }
                Text(item.perMonth).font(Brand.font(23, weight: 540, width: 112))
                Text(item.charged).font(Brand.font(14)).foregroundStyle(Brand.dim)
            }
        }
    }
    private func button(_ item: PlanOffer, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        let isPicked = offer == item, shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return Button(action: action) {
            label()
            .foregroundStyle(Brand.light).padding(.horizontal, 18).padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
            .background(Brand.bar, in: shape)
            .overlay(shape.strokeBorder(isPicked ? AnyShapeStyle(Brand.coral) : AnyShapeStyle(.white.opacity(0.16)), lineWidth: isPicked ? 2 : 1))
            .contentShape(shape)
        }
        .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }
}

struct PlanStep: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 19) {
            Heading(title)
            Text(detail).foregroundStyle(Brand.dim).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            if model.access != .unchecked { OfferPicker(offer: $model.offer) { model.openPage("companies/") }.disabled(model.isBusy || model.isWaitingForCard) }
            if model.access == .none { TrialTimeline(offer: model.offer) }
            HStack(spacing: 24) {
                if model.access == .unchecked { NextButton(title: "Check again", model: model, action: model.checkPlan) } else {
                    NextButton(title: model.isWaitingForCard ? "Open the page again" : model.access == .none ? "Start free trial" : "Start again", model: model, action: model.startTrial)
                }
                Link("Log out") { model.cancel(); model.logOut() }
            }
            if model.access != .unchecked {
                HStack(spacing: 10) {
                    Text("Renews until you cancel.").foregroundStyle(Brand.dim)
                    Link("Terms") { model.openPage("terms.html") }.accessibilityLabel("Read the terms")
                }.font(Brand.font(14))
            }
            if model.isWaitingForCard { Text("Finish in your browser. Nimble continues by itself.").foregroundStyle(Brand.dim) }
        }
    }
    private var title: String {
        switch model.access {
        case .unchecked: "Let's check your plan."
        case .ended: "Your plan has ended."
        default: "Go hands-free."
        }
    }
    private var detail: String {
        switch model.access {
        case .unchecked: "Nimble needs to go online for a moment."
        case .ended: "Pick a plan to keep going. Cancel anytime."
        default: model.plan?.isTeamFull == true ? "Your company's team plan is full. Ask whoever pays for it, or pick your own."
            : "Free for 7 days. Your card goes on Stripe's secure page."
        }
    }
}
