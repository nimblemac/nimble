import NimbleCore
import SwiftUI

/// The big window: first the steps to get going, then the home page with its menu.
struct MainView: View {
    @Bindable var model: AppModel
    let controller: Controller
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        ZStack(alignment: .top) {
            Brand.window
            Group { if model.page == .settings { SettingsView(model: model, controller: controller) } else { steps } }
                .accessibilityHidden(model.isMenuOpen)
            if model.isMenuOpen {
                Brand.shade.opacity(0.18).contentShape(.rect).onTapGesture { model.isMenuOpen = false }.accessibilityHidden(true).transition(.opacity)
                Menu(model: model).transition(isCalm ? .opacity : .move(edge: .top)).onExitCommand { model.isMenuOpen = false }
            }
            TopBar(model: model)
        }
        .animation(isCalm ? .easeOut(duration: 0.15) : .smooth(duration: 0.34), value: model.isMenuOpen)
        .disabled(model.update != nil || showsSoundTip).accessibilityHidden(model.update != nil || showsSoundTip)
        .overlay {
            if let update = model.update { UpdateCard(model: model, update: update) } else if showsSoundTip {
                SoundTip { Preferences.shared.hasSeenSoundTip = true }.transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: showsSoundTip)
        .ignoresSafeArea()
        .frame(minWidth: 780, minHeight: 640)
        .font(Brand.body).foregroundStyle(Brand.text).tint(Brand.accent)
        .environment(\.colorScheme, .light)
    }

    /// The first time someone is home and ready to talk.
    private var showsSoundTip: Bool {
        model.page == .settings && model.tab == .home && !Preferences.shared.hasSeenSoundTip && Preferences.shared.ignoresOwnSound
    }

    private var pageName: String { String(describing: model.page) }

    private var steps: some View {
        ZStack(alignment: .top) {
            if model.page != .welcome { Glow() }
            VStack(spacing: 0) {
                if let progress = model.progress { line(progress).frame(maxWidth: 520).padding(.horizontal, 40).padding(.top, 14) }
                ZStack(alignment: .top) { step.id(pageName).transition(Motion.turn(isCalm)) }.animation(isCalm ? .easeOut(duration: 0.15) : Motion.page, value: pageName)
            }.padding(.top, model.page == .welcome ? 0 : TopBar.height)
        }
    }

    private func line(_ progress: Double) -> some View {
        Capsule().fill(Brand.shade.opacity(0.14)).frame(height: 6)
            .overlay(alignment: .leading) {
                GeometryReader { area in Capsule().fill(Brand.accent).frame(width: area.size.width * progress) }
            }
            .animation(isCalm ? nil : .spring(duration: 0.6, bounce: 0.25), value: progress)
            .accessibilityElement().accessibilityLabel("Setup").accessibilityValue("\(Int(progress * 100)) percent done")
    }

    @ViewBuilder private var step: some View {
        switch model.page {
        case .welcome: WelcomeStep(model: model)
        case .goal: GoalStep(model: model)
        case .source: SourceStep(model: model)
        case .work: WorkStep(model: model)
        case .textSize: TextSizeStep(model: model)
        case .startUp: StartUpStep(model: model)
        case .review: ReviewStep(model: model)
        case .leave: LeaveStep(model: model)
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
