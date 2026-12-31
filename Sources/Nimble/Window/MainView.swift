import NimbleCore
import SwiftUI

/// The big window: first the steps to get going, then the settings.
struct MainView: View {
    @Bindable var model: AppModel
    let controller: Controller
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        ZStack(alignment: .top) {
            background
            Group { if model.page == .settings { SettingsView(model: model, controller: controller) } else { steps } }
                .disabled(model.newVersion != nil).accessibilityHidden(model.newVersion != nil)
            Text("nimble").font(Brand.font(24, weight: 560, width: 112)).tracking(-1.1).foregroundStyle(Brand.light)
                .padding(.top, 20).accessibilityAddTraits(.isHeader)
            if let version = model.newVersion { UpdateCard(model: model, version: version) }
        }
        .frame(minWidth: 960, minHeight: 700).ignoresSafeArea()
        .font(Brand.font(16)).foregroundStyle(Brand.light).tint(Brand.coral)
        .environment(\.colorScheme, .dark)
    }

    private var background: some View {
        GeometryReader { area in
            Rectangle().fill(Brand.ink).overlay(
                EllipticalGradient(stops: [.init(color: Color(hex: 0x12443B), location: 0), .init(color: Color(hex: 0x08211E), location: 0.55),
                                           .init(color: Brand.ink, location: 1)],
                                   center: model.page == .settings ? .init(x: 0.1, y: 0) : .init(x: 0.28, y: 0.46),
                                   startRadiusFraction: 0, endRadiusFraction: 0.62)
                    .frame(width: area.size.width, height: area.size.height))
        }.accessibilityHidden(true)
    }

    private var steps: some View {
        HStack(spacing: 0) {
            Group {
                if MetalMark.page != nil { MetalMark() } else { Mark().padding(90) }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 66)
                if let progress = model.progress { line(progress).padding(.bottom, 34) }
                step.id(name).transition(arrival)
                Message(model: model).padding(.top, 22)
                Spacer(minLength: 20)
            }
            .frame(width: 430, alignment: .leading).padding(.trailing, 72)
            .animation(.easeOut(duration: 0.3), value: name)
        }
    }

    private func line(_ progress: Double) -> some View {
        Capsule().fill(.white.opacity(0.12)).frame(height: 4)
            .overlay(alignment: .leading) {
                GeometryReader { area in Capsule().fill(Brand.coral).frame(width: area.size.width * progress) }
            }
            .animation(isCalm ? nil : .spring(duration: 0.6), value: progress)
            .accessibilityElement().accessibilityLabel("Setup").accessibilityValue("\(Int(progress * 100)) percent done")
    }

    /// The old page goes at once, so two pages are never seen on top of each other.
    private var arrival: AnyTransition {
        .asymmetric(insertion: isCalm ? .opacity : .opacity.combined(with: .offset(y: 14)), removal: .identity)
    }

    private var name: String { String(describing: model.page) }

    @ViewBuilder private var step: some View {
        switch model.page {
        case .welcome: WelcomeStep(model: model)
        case .goal: GoalStep(model: model)
        case .practice: PracticeStep(model: model, controller: controller)
        case .permission(let item): PermissionStep(model: model, item: item)
        case .ready: ReadyStep(model: model)
        case .signUp: SignUpStep(model: model)
        case .logIn: LogInStep(model: model)
        case .forgot: ForgotStep(model: model)
        case .code(let email, let kind): CodeStep(model: model, email: email, kind: kind)
        case .newPassword: NewPasswordStep(model: model)
        case .plan: PlanStep(model: model)
        case .connect: ConnectStep(model: model)
        case .settings: EmptyView()
        }
    }
}
