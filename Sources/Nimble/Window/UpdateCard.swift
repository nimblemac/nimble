import SwiftUI

/// Covers the big window when there's a newer Nimble. Closing the window still leaves the bar working.
struct UpdateCard: View {
    let model: AppModel
    let version: String

    var body: some View {
        ZStack {
            Brand.ink.opacity(0.72)
            VStack(alignment: .leading, spacing: 18) {
                Heading("Update available.", size: 40)
                Text("Nimble \(version) is ready. It takes a few seconds, and your settings stay as they are.")
                    .font(Brand.font(17)).foregroundStyle(Brand.dim).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 22) {
                    Button(model.isUpdating ? "Updating…" : "Download update", action: model.installUpdate)
                        .buttonStyle(.main).keyboardShortcut(.defaultAction).disabled(model.isUpdating)
                    if !model.updateProblem.isEmpty { Link("Get it from the website", action: model.getUpdate) }
                }.padding(.top, 8)
                if !model.updateProblem.isEmpty {
                    Text(model.updateProblem).font(Brand.font(15, weight: 500)).fixedSize(horizontal: false, vertical: true)
                        .onAppear { AccessibilityNotification.Announcement(model.updateProblem).post() }
                }
            }
            .padding(38).frame(width: 480, alignment: .leading)
            .background(Color(hex: 0x0D2E29), in: .rect(cornerRadius: 34, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 34, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom)))
            .shadow(color: .black.opacity(0.5), radius: 40, y: 20)
        }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }
}
