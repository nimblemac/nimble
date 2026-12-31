import NimbleCore
import SwiftUI

/// The main button of each step. It says when it is working.
struct NextButton: View {
    let title: String
    let model: AppModel
    let action: () -> Void
    var body: some View {
        Button(model.isBusy ? "One moment…" : title, action: action).buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(model.isBusy)
    }
}

/// Email, then password, then the two boxes. One small thing at a time.
struct SignUpStep: View {
    @Bindable var model: AppModel
    @State private var email = ""
    @State private var password = ""
    @State private var acceptsTerms = false
    @State private var isAdult = false

    var body: some View {
        switch model.signUpPart {
        case 0:
            StepPage(title: "What’s your email?", detail: "You use it to log in. We send a code to check it’s yours.", model: model) {
                Field(label: "Email", text: $email, kind: .username, startsFocused: true, onSubmit: nextEmail)
            } buttons: {
                Link("I have an account") { model.go(to: .logIn) }
                NextButton(title: "Next", model: model, action: nextEmail)
            }
        case 1:
            StepPage(title: "Choose a password", detail: "Use \(SignUpRules.shortestPassword) characters or more.", model: model, onBack: { back(to: 0) }) {
                Field(label: "Password", text: $password, isSecret: true, kind: .newPassword, startsFocused: true, onSubmit: nextPassword)
            } buttons: { NextButton(title: "Next", model: model, action: nextPassword) }
        default:
            StepPage(title: "Two things to agree to", model: model, onBack: { back(to: 1) }) {
                VStack(alignment: .leading, spacing: 16) {
                    Toggle("I accept the terms", isOn: $acceptsTerms)
                    Toggle("I’m 18 or older", isOn: $isAdult)
                }.toggleStyle(.checkbox).controlSize(.large).font(Brand.body)
                HStack(spacing: 18) { Link("Read the terms") { model.openPage("terms.html") }; Link("Read the privacy policy") { model.openPage("privacy.html") } }
            } buttons: {
                Link("I have an account") { model.go(to: .logIn) }
                NextButton(title: "Create account", model: model) { model.signUp(email, password, acceptsTerms: acceptsTerms, isAdult: isAdult) }
            }
        }
    }
    private func nextEmail() { model.checkEmail(email) }
    private func nextPassword() { model.checkPassword(password) }
    private func back(to part: Int) { model.problem = ""; model.signUpPart = part }
}

struct LogInStep: View {
    let model: AppModel
    @State private var email = ""
    @State private var password = ""
    var body: some View {
        StepPage(title: "Welcome back", model: model) {
            Field(label: "Email", text: $email, kind: .username, startsFocused: true)
            Field(label: "Password", text: $password, isSecret: true, kind: .password, onSubmit: go)
            HStack(spacing: 18) { Link("Forgot password") { model.go(to: .forgot) }; Link("Create an account") { model.go(to: .signUp) } }
        } buttons: { NextButton(title: "Log in", model: model, action: go) }
    }
    private func go() { model.logIn(email, password) }
}

struct ForgotStep: View {
    let model: AppModel
    @State private var email = ""
    var body: some View {
        StepPage(title: "Forgot your password?", detail: "We email you a code, then you choose a new one.", model: model, onBack: { model.go(to: .logIn) }) {
            Field(label: "Email", text: $email, kind: .username, startsFocused: true, onSubmit: go)
        } buttons: { NextButton(title: "Email me a code", model: model, action: go) }
    }
    private func go() { model.forgot(email) }
}

struct CodeStep: View {
    let model: AppModel
    let email: String
    let kind: AccountService.CodeKind
    @State private var code = ""
    var body: some View {
        StepPage(title: "Check your email", detail: "We sent 6 digits to \(email).", model: model, onBack: { model.go(to: kind == .signup ? .signUp : .forgot) }) {
            #if NIMBLE_PREVIEW
            Text("Preview copy: no email is sent. Use \(PreviewServer.code).").foregroundStyle(Brand.accent)
            #endif
            Field(label: "Code", text: $code, kind: .oneTimeCode, startsFocused: true, onSubmit: go)
        } buttons: {
            Link("Send again") { model.resend(to: email, kind) }
            NextButton(title: "Next", model: model, action: go)
        }
        .onChange(of: code) { if SignUpRules.cleanCode(code) != nil { go() } }
    }
    private func go() { model.confirm(code, for: email, kind) }
}

struct NewPasswordStep: View {
    let model: AppModel
    @State private var password = ""
    var body: some View {
        StepPage(title: "Choose a new password", detail: "Use \(SignUpRules.shortestPassword) characters or more.", model: model) {
            Field(label: "Password", text: $password, isSecret: true, kind: .newPassword, startsFocused: true, onSubmit: go)
        } buttons: { NextButton(title: "Save", model: model, action: go) }
    }
    private func go() { model.setPassword(password) }
}
