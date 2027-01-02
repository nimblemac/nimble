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

/// One way to pay, with the price as the biggest thing on it.
private struct PriceCard: View {
    let offer: PlanOffer
    let isPicked: Bool
    let action: () -> Void
    @State private var isOver = false
    @Environment(\.accessibilityReduceMotion) private var isCalm

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text(offer.title).font(Brand.strong)
                    if let badge = offer.badge {
                        Text(badge).font(Brand.small).foregroundStyle(.white).padding(.horizontal, 9).padding(.vertical, 3).background(Brand.accent, in: .capsule)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: isPicked ? "checkmark.circle.fill" : "circle").font(.system(size: 21)).foregroundStyle(isPicked ? Brand.accent : Brand.soft.opacity(0.6))
                        .contentTransition(.symbolEffect(.replace))
                }.frame(height: 26)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    if offer == .yearly { Text(PlanOffer.monthly.amount).font(Brand.font(23)).foregroundStyle(Brand.soft).overlay { Capsule().fill(Brand.soft).frame(height: 1.5) }.accessibilityLabel("Instead of \(PlanOffer.monthly.amount)") }
                    Text(offer.amount).font(Brand.headline).tracking(-1.6)
                    Text("a month").font(Brand.small).foregroundStyle(Brand.soft)
                }
                Text(offer.charged).font(Brand.small).foregroundStyle(Brand.soft)
            }
            .foregroundStyle(Brand.text).padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Glass(shape: shape, isLifted: isPicked || isOver)).overlay(shape.strokeBorder(isPicked ? Brand.accent : .clear, lineWidth: 2)).contentShape(shape)
        }
        .buttonStyle(Springy()).onHover { isOver = $0 }
        .animation(isCalm ? nil : Motion.spring, value: isPicked).animation(isCalm ? nil : Motion.spring, value: isOver)
        .accessibilityElement(children: .combine).accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }
}

/// Shown once the free commands are used, or when someone wants to start early.
struct PlanStep: View {
    @Bindable var model: AppModel
    private var canGoBack: Bool { (model.freeLeft ?? 0) > 0 }

    var body: some View {
        StepPage(title: title, detail: detail, model: model, onBack: canGoBack ? { model.cancel(); model.moveOn() } : nil) {
            if model.access != .unchecked {
                HStack(spacing: 12) {
                    ForEach(PlanOffer.personal, id: \.self) { item in
                        PriceCard(offer: item, isPicked: model.offer == item) { model.offer = item }
                    }
                }.disabled(model.isBusy || model.isWaitingForCard).rises(1)
                if model.access == .none { TrialTimeline(offer: model.offer).rises(2) }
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
        case .none: return "Start my free week"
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
            return (canGoBack ? "" : "Your \(FreeCommands.limit) free commands are used. ") + "You pay $0 today. You add a card on Stripe’s secure page."
        }
    }
}
