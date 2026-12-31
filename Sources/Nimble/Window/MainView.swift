import NimbleCore
import SwiftUI

/// The big window: first the steps to get going, then the settings.
struct MainView: View {
    @Bindable var model: AppModel
    let controller: Controller
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        ZStack {
            Brand.window
            Group { if model.page == .settings { SettingsView(model: model, controller: controller) } else { steps } }
                .disabled(model.newVersion != nil).accessibilityHidden(model.newVersion != nil)
            if let version = model.newVersion { UpdateCard(model: model, version: version) }
        }
        .frame(minWidth: 780, minHeight: 640)
        .font(Brand.body).foregroundStyle(Brand.text).tint(Brand.accent)
        .environment(\.colorScheme, .light)
    }

    private var steps: some View {
        VStack(spacing: 0) {
            if let progress = model.progress { line(progress).frame(maxWidth: 520).padding(.horizontal, 40).padding(.top, 26) }
            step.id(String(describing: model.page))
        }
    }

    private func line(_ progress: Double) -> some View {
        Capsule().fill(Brand.shade.opacity(0.14)).frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { area in Capsule().fill(Brand.accent).frame(width: area.size.width * progress) }
            }
            .animation(isCalm ? nil : .easeOut(duration: 0.35), value: progress)
            .accessibilityElement().accessibilityLabel("Setup").accessibilityValue("\(Int(progress * 100)) percent done")
    }

    @ViewBuilder private var step: some View {
        switch model.page {
        case .welcome: WelcomeStep(model: model)
        case .goal: GoalStep(model: model)
        case .source: SourceStep(model: model)
        case .textSize: TextSizeStep(model: model)
        case .practice: PracticeStep(model: model, controller: controller)
        case .tryOut: TryOutStep(model: model, controller: controller)
        case .permission(let item): PermissionStep(model: model, item: item)
        case .ready: ReadyStep(model: model)
        case .signUp: SignUpStep(model: model)
        case .logIn: LogInStep(model: model)
        case .forgot: ForgotStep(model: model)
        case .code(let email, let kind): CodeStep(model: model, email: email, kind: kind)
        case .newPassword: NewPasswordStep(model: model)
        case .offer, .plan: PlanStep(model: model)
        case .connect: ConnectStep(model: model)
        case .settings: EmptyView()
        }
    }
}
