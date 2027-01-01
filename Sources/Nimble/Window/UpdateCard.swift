import NimbleCore
import SwiftUI

/// Covers the big window when there's a newer Nimble. Closing the window still leaves the bar working.
struct UpdateCard: View {
    let model: AppModel
    let update: Offer

    private var words: String {
        update.isEarly ? "You get Nimble \(update.version) before everyone else. Something may not work yet, and your settings stay as they are."
            : "Nimble \(update.version) is ready. It takes a few seconds, and your settings stay as they are."
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(alignment: .leading, spacing: 18) {
                Heading(update.isEarly ? "Early version ready" : "Update available")
                Text(words)
                    .font(Brand.body).foregroundStyle(Brand.soft).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 22) {
                    Button(model.isUpdating ? "Updating…" : "Download update", action: model.installUpdate)
                        .buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(model.isUpdating)
                    if !model.updateProblem.isEmpty { Link("Get it from the website", action: model.getUpdate) }
                    else { if update.isEarly { Link("Stop testing") { model.testEarly(false) }.disabled(model.isBusy || model.isUpdating) } else { Link("What’s new") { model.openPage("whats-new/") } } }
                }.padding(.top, 8)
                if !model.updateProblem.isEmpty {
                    Text(model.updateProblem).font(Brand.strong).foregroundStyle(Brand.problem).fixedSize(horizontal: false, vertical: true)
                        .onAppear { AccessibilityNotification.Announcement(model.updateProblem).post() }
                }
            }
            .padding(28).frame(width: 440, alignment: .leading)
            .background(.white, in: .rect(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Brand.line))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
        }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }
}
