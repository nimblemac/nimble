import NimbleCore
import SwiftUI

/// Shown once. Nothing else tells people why Nimble ignores them while a song plays.
struct SoundTip: View {
    let onDone: () -> Void
    var body: some View {
        ZStack {
            Color.black.opacity(0.45)
            VStack(alignment: .leading, spacing: 22) {
                Heading("Playing music?\nSay “Nimble” first.")
                VStack(alignment: .leading, spacing: 18) {
                    row("speaker.wave.2.fill", "When your Mac plays sound", "Say “Nimble, open Notes”. Then it knows it’s you, not the song or video.")
                    row("speaker.slash.fill", "When it’s quiet", "Just talk normally. Say “Open Notes”.")
                }
                Button("Got it", action: onDone).buttonStyle(.main).keyboardShortcut(.defaultAction).padding(.top, 4)
            }
            .padding(30).frame(width: 470, alignment: .leading)
            .background(.white, in: .rect(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Brand.line))
            .shadow(color: .black.opacity(0.25), radius: 30, y: 12)
        }
        .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
    }

    private func row(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(Brand.accent).frame(width: 28).padding(.top, 3).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Brand.strong)
                Detail(detail)
            }
        }
    }
}
