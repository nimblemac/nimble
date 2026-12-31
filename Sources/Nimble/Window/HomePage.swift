import NimbleCore
import SwiftUI

/// Where Nimble opens: the glass N, how to talk, and one thing to try.
struct HomePage: View {
    let model: AppModel
    let controller: Controller
    @State private var turn = 0

    private var ideas: [String] {
        let simple = (0..<3).flatMap { place in Ideas.instant.map { $0.phrases[place] } }
        return model.freeLeft == nil ? zip(Preferences.shared.goal.examples + Ideas.needsAI, simple).flatMap { [$0, $1] } : simple
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            if GlassMark.page != nil { GlassMark().accessibilityHidden(true) } else { Glow() }
            VStack(spacing: 0) {
                Text("Press \(Preferences.shared.shortcut.name)\nand talk.").font(Brand.headline).tracking(-1.6).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                HStack(spacing: 10) {
                    Text("Try “\(ideas[turn % ideas.count])”").font(Brand.font(19)).foregroundStyle(Brand.soft).contentTransition(.opacity)
                    Button { withAnimation(.easeOut(duration: 0.2)) { turn += 1 } } label: {
                        Image(systemName: "arrow.clockwise").font(.system(size: 14, weight: .semibold)).frame(width: 32, height: 32).background(Glass(shape: Circle())).contentShape(.circle)
                    }.buttonStyle(.plain).foregroundStyle(Brand.accent).help("Another idea").accessibilityLabel("Another idea")
                }.padding(.top, 14)
                Button(controller.mode == .off ? "Start listening" : "Stop listening", action: controller.toggleListening).buttonStyle(.main).padding(.top, 22)
                FreeCounter(model: model).frame(height: 44).padding(.top, 14)
            }.padding(.horizontal, 40).padding(.bottom, 20)
            Message(model: model).padding(.bottom, 4)
        }
    }
}

/// How many free commands are left, or how the plan is doing.
private struct FreeCounter: View {
    let model: AppModel
    var body: some View {
        if let left = model.freeLeft {
            VStack(spacing: 9) {
                HStack(spacing: 6) {
                    ForEach(0..<FreeCommands.limit, id: \.self) { Circle().fill($0 < left ? Brand.accent : Brand.shade.opacity(0.18)).frame(width: 7, height: 7) }
                }
                Text("\(left) free \(left == 1 ? "command" : "commands") left")
            }.font(Brand.small).foregroundStyle(Brand.soft).accessibilityElement(children: .combine)
        } else if case .trial(let days) = model.access {
            Text(days == 1 ? "1 free day left" : "\(days) free days left").font(Brand.small).foregroundStyle(Brand.soft)
        }
    }
}
