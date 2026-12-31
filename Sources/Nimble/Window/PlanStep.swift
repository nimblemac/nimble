import NimbleCore
import SwiftUI

/// What happens with money and on which day, so nobody is surprised.
struct TrialTimeline: View {
    let offer: PlanOffer
    private static let reminderDay = 4, lastDay = 7

    private var steps: [(icon: String, day: String, what: String)] {
        [("lock.open.fill", "Today", "Everything unlocks. You pay $0."),
         ("bell.fill", date(Self.reminderDay), "We email you a reminder."),
         ("creditcard.fill", date(Self.lastDay), "\(offer.price) begins, unless you cancelled.")]
    }
    private func date(_ days: Int) -> String {
        (Calendar.current.date(byAdding: .day, value: days, to: .now) ?? .now).formatted(.dateTime.month(.wide).day())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(steps.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: steps[index].icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(index == 0 ? .white : Brand.accent)
                        .frame(width: 32, height: 32).background(index == 0 ? Brand.accent : Brand.accent.opacity(0.13), in: .circle)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(steps[index].day).font(Brand.strong)
                        Text(steps[index].what).font(Brand.body).foregroundStyle(Brand.soft).fixedSize(horizontal: false, vertical: true)
                    }.padding(.bottom, index == steps.count - 1 ? 0 : 14)
                }
                .background(alignment: .topLeading) { // The line that joins the days.
                    if index < steps.count - 1 { Rectangle().fill(Brand.shade.opacity(0.18)).frame(width: 2).padding(.leading, 15).padding(.top, 32) }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// Shown once the free commands are used, or when someone wants to start early.
struct PlanStep: View {
    @Bindable var model: AppModel
    private var canGoBack: Bool { (model.freeLeft ?? 0) > 0 }

    var body: some View {
        StepPage(title: title, detail: detail, model: model, onBack: canGoBack ? { model.cancel(); model.moveOn() } : nil) {
            if model.access == .none { TrialTimeline(offer: model.offer) }
            if model.access != .unchecked {
                HStack(spacing: 12) {
                    ForEach(PlanOffer.personal, id: \.self) { item in
                        Choice(title: item.title, detail: item == .yearly ? "\(item.charged)\n\(item.badge ?? "")" : "\(item.charged)\n", isPicked: model.offer == item) { model.offer = item }
                    }
                }.disabled(model.isBusy || model.isWaitingForCard)
                HStack(spacing: 6) {
                    Text("Renews until you cancel. Cancel anytime.").foregroundStyle(Brand.soft)
                    Link("Terms") { model.openPage("terms.html") }
                }.font(Brand.small)
            }
            if model.isWaitingForCard { Text("Finish in your browser. Nimble continues by itself.") }
        } buttons: {
            if !canGoBack { Link("Log out") { model.cancel(); model.logOut() } }
            NextButton(title: button, model: model, action: go)
        }
    }

    private func go() { if model.access == .unchecked { model.checkPlan() } else { model.startTrial() } }
    private var button: String {
        switch model.access {
        case .unchecked: return "Check again"
        case _ where model.isWaitingForCard: return "Open the page again"
        case .none: return "Add my card"
        default: return "Start again"
        }
    }
    private var title: String {
        switch model.access {
        case .unchecked: return "Let’s check your plan"
        case .ended: return "Your plan has ended"
        default: return "Keep going, free for 7 days"
        }
    }
    private var detail: String {
        switch model.access {
        case .unchecked: return "Nimble needs to go online for a moment."
        case .ended: return "Choose a plan to keep going. Cancel anytime."
        default:
            if model.plan?.isTeamFull == true { return "Your company’s team plan is full. Ask whoever pays for it, or choose your own." }
            return (canGoBack ? "" : "Your \(FreeCommands.limit) free commands are used. ") + "You pay $0 today, on Stripe’s secure page."
        }
    }
}
