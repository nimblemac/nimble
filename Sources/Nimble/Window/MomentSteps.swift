import NimbleCore
import SwiftUI

/// Asked once. Without this, Nimble is gone after a restart and the shortcut does nothing.
struct StartUpStep: View {
    let model: AppModel
    var body: some View {
        StepPage(title: "Open Nimble when your Mac starts?", detail: "Then \(Preferences.shared.shortcut.name) always works. You can change it later in the menu.", model: model) {
            EmptyView()
        } buttons: {
            Button("No") { model.choose(startsWithMac: false) }.buttonStyle(.quiet)
            Button("Yes") { model.choose(startsWithMac: true) }.buttonStyle(.main).keyboardShortcut(.defaultAction)
        }
    }
}

/// Asked once, after 20 commands, and the same way for everyone.
struct ReviewStep: View {
    let model: AppModel
    @State private var stars = 0
    @State private var words = ""
    @State private var mayShow = false
    @State private var name = ""
    private var review: Review? { Review(stars: stars, words: words, mayShow: mayShow, name: name) }

    var body: some View {
        StepPage(title: "How do you like Nimble?", detail: "Be honest. We read every one.", model: model) {
            HStack(spacing: 10) {
                ForEach(1...5, id: \.self) { count in
                    Button { stars = count } label: {
                        Image(systemName: count <= stars ? "star.fill" : "star").font(.system(size: 34)).frame(width: 48, height: 48).contentShape(.rect)
                            .symbolEffect(.bounce, value: stars)
                    }.buttonStyle(Springy()).foregroundStyle(Brand.accent)
                        .accessibilityLabel(count == 1 ? "1 star" : "\(count) stars").accessibilityAddTraits(stars == count ? .isSelected : [])
                }
            }
            if stars > 0 {
                Field(label: "Why? (if you want to say)", text: $words)
                Toggle("You may show this on nimblemac.com with my first name", isOn: $mayShow).toggleStyle(.checkbox).controlSize(.large)
                if mayShow { Field(label: "First name", text: $name, kind: .givenName) }
            }
        } buttons: {
            Link("Not now", action: model.moveOn)
            NextButton(title: "Send", model: model) { if let review { model.send(review) } }.disabled(review == nil)
        }
    }
}

/// Cancelling. The way out is on every screen, and nobody has to say why.
struct LeaveStep: View {
    let model: AppModel
    @State private var picked: CancelReason?
    @State private var part = Part.why
    private enum Part { case why, offer, sure }

    var body: some View {
        switch part {
        case .why: why
        case .offer: offer
        case .sure: sure
        }
    }

    private var why: some View {
        StepPage(title: "Why are you leaving?", detail: "One click helps us make Nimble better. You can also skip it.", model: model, onBack: stay) {
            if Preferences.shared.commandsDone > 0 { DoneForYou(count: Preferences.shared.commandsDone).rises(1) }
            VStack(spacing: 10) {
                ForEach(CancelReason.allCases, id: \.self) { item in Choice(title: item.title, isPicked: picked == item) { picked = item } }
            }
        } buttons: {
            Link("Skip") { next(nil) }.disabled(model.isBusy)
            NextButton(title: "Next", model: model) { next(picked) }.disabled(picked == nil)
        }
    }

    private var offer: some View {
        StepPage(title: "Stay for half the price?", detail: "50% off for 3 months.", model: model) {
            HalfPriceTimeline()
            Text("It renews until you cancel, and you can cancel anytime.").font(Brand.small).foregroundStyle(Brand.soft)
        } buttons: {
            Button("Cancel my plan", action: model.cancelPlan).buttonStyle(.quiet).disabled(model.isBusy)
            NextButton(title: "Keep it for $6", model: model, action: model.takeOffer)
        }
    }

    private var sure: some View {
        StepPage(title: "Cancel your plan?", detail: until, model: model, onBack: stay) { EmptyView() } buttons: {
            NextButton(title: "Cancel my plan", model: model, action: model.cancelPlan)
        }
    }

    private var until: String {
        guard let day = (model.plan?.periodEnd ?? model.plan?.trialEnd)?.formatted(date: .long, time: .omitted) else { return "You won’t be charged again." }
        return "You can use Nimble until \(day), and you won’t be charged again."
    }
    private func next(_ reason: CancelReason?) { model.leave(because: reason) { part = $0 ? .offer : .sure } }
    private func stay() { model.go(to: .settings); model.tab = .plan }
}

/// The real number from this Mac, so they know what they have used before they decide.
private struct DoneForYou: View {
    let count: Int
    var body: some View {
        HStack(spacing: 16) {
            Text(count.formatted()).font(Brand.headline).tracking(-1.6).foregroundStyle(Brand.accent)
            Text(count == 1 ? "thing Nimble has done for you on this Mac" : "things Nimble has done for you on this Mac")
        }.padding(.horizontal, 22).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
            .background(Glass(shape: RoundedRectangle(cornerRadius: 24, style: .continuous))).accessibilityElement(children: .combine)
    }
}

private struct HalfPriceTimeline: View {
    private static let steps = [("tag.fill", "Your next 3 payments", "$6 a month instead of $12."), ("creditcard.fill", "After that", "$12 a month again.")]
    var body: some View {
        Card {
            ForEach(Self.steps, id: \.1) { icon, title, detail in
                Row(title, detail) { Image(systemName: icon).foregroundStyle(Brand.accent).accessibilityHidden(true) }
            }
        }
    }
}
