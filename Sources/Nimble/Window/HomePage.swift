import NimbleCore
import SwiftUI

/// Where Nimble opens. With free commands left it shows what to say now, and after that the glass N.
struct HomePage: View {
    let model: AppModel
    let controller: Controller
    var body: some View {
        if let left = model.freeLeft { FreeHome(model: model, controller: controller, left: left) } else { CalmHome(model: model, controller: controller) }
    }
}

private struct ListenButton: View {
    let controller: Controller
    var body: some View {
        Button(controller.mode == .off ? "Start listening" : "Stop listening", action: controller.toggleListening).buttonStyle(.main)
    }
}

/// The glass N, how to talk, and one thing to try.
private struct CalmHome: View {
    let model: AppModel
    let controller: Controller
    @State private var turn = 0

    private var ideas: [String] {
        let simple = (0..<3).flatMap { place in Ideas.instant.map { $0.phrases[place] } }
        return zip(Preferences.shared.goal.examples + Ideas.needsAI, simple).flatMap { [$0, $1] }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if GlassMark.page != nil { GlassMark().accessibilityHidden(true) } else { Glow() }
            VStack(spacing: 0) {
                Text("Press \(Preferences.shared.shortcut.name)\nand talk.").font(Brand.headline).tracking(-1.6).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    Text("Try “\(ideas[turn % ideas.count])”").font(Brand.font(19)).foregroundStyle(Brand.soft).contentTransition(.opacity).id(turn).transition(.push(from: .bottom).combined(with: .opacity))
                    Button { withAnimation(.smooth(duration: 0.35)) { turn += 1 } } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .semibold)).frame(width: 32, height: 32).background(Glass(shape: Circle())).contentShape(.circle)
                    }.buttonStyle(.plain).foregroundStyle(Brand.accent).help("Another idea").accessibilityLabel("Another idea")
                }.padding(.top, 14)
                ListenButton(controller: controller).padding(.top, 22)
                DownloadCard(model: model).frame(maxWidth: 520).padding(.top, 22)
                DaysLeft(model: model).frame(height: 44).padding(.top, 14)
            }.padding(.horizontal, 40).padding(.bottom, 20)
            Message(model: model).padding(.bottom, 4)
        }
    }
}

/// How the free week is doing.
private struct DaysLeft: View {
    let model: AppModel
    var body: some View {
        if case .trial(let days) = model.access {
            Text(days == 1 ? "1 free day left" : "\(days) free days left").font(Brand.small).foregroundStyle(Brand.soft)
        }
    }
}
