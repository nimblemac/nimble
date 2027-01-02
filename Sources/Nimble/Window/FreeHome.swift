import NimbleCore
import SwiftUI

/// Home while there are free commands left: one thing to say now, how many are left, and more ideas below.
struct FreeHome: View {
    let model: AppModel
    let controller: Controller
    let left: Int

    var body: some View {
        ZStack(alignment: .top) {
            Glow()
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    TryCard(controller: controller, left: left).rises()
                    DownloadCard(model: model).rises(1)
                    Message(model: model)
                    VStack(alignment: .leading, spacing: 16) {
                        Text("More to say").font(Brand.title).tracking(-1).accessibilityAddTraits(.isHeader).rises(1)
                        IdeaList(narrowest: 220, withAI: "Later, with AI")
                    }
                }.frame(maxWidth: 900).frame(maxWidth: .infinity).padding(.horizontal, 40).padding(.top, 20).padding(.bottom, 40)
            }.scrollBounceBehavior(.basedOnSize).padding(.top, TopBar.height)
        }
    }
}

/// The one thing to do. It changes after every command that worked, and fits what they said they want help with.
private struct TryCard: View {
    let controller: Controller
    let left: Int
    @Environment(\.accessibilityReduceMotion) private var isCalm
    private var phrase: String { Preferences.shared.goal.suggestion(after: FreeCommands.limit - left) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 30) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Press \(Preferences.shared.shortcut.name) and say").font(Brand.body)
                Text("“\(phrase)”").font(Brand.headline).tracking(-1.6).fixedSize(horizontal: false, vertical: true)
                    .id(phrase).transition(Motion.turn(isCalm)).padding(.top, 8).accessibilityAddTraits(.isHeader)
                Button(controller.mode == .off ? "Start listening" : "Stop listening", action: controller.toggleListening)
                    .buttonStyle(Push(fill: .white, words: Brand.accent)).padding(.top, 26)
            }.frame(maxWidth: .infinity, alignment: .leading)
            FreeCount(left: left)
        }
        .foregroundStyle(.white).padding(34)
        .background(LinearGradient(colors: [Color(hex: 0x2A7D67), Color(hex: 0x14453A)], startPoint: .topLeading, endPoint: .bottomTrailing), in: .rect(cornerRadius: 30, style: .continuous))
        .shadow(color: Brand.shade.opacity(0.28), radius: 26, y: 14)
        .animation(isCalm ? nil : Motion.page, value: left)
    }
}

private struct FreeCount: View {
    let left: Int
    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            Text("\(left)").font(Brand.headline).contentTransition(.numericText(value: Double(left)))
            Text("free \(left == 1 ? "command" : "commands") left").font(Brand.small)
            HStack(spacing: 5) {
                ForEach(0..<FreeCommands.limit, id: \.self) { Circle().fill(.white.opacity($0 < left ? 1 : 0.28)).frame(width: 7, height: 7) }
            }.padding(.top, 4)
        }.fixedSize().accessibilityElement(children: .ignore).accessibilityLabel("\(left) of \(FreeCommands.limit) free commands left")
    }
}
