import AppKit
import SwiftUI

/// Draws a number on each control. Clicks pass straight through it.
@MainActor
final class NumberOverlay {
    private var panels: [NSPanel] = []

    func show(_ elements: [ScreenElement]) {
        hide()
        guard let mainHeight = NSScreen.screens.first?.frame.height else { return }
        panels = NSScreen.screens.map { screen in
            let panel = NSPanel(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                                backing: .buffered, defer: false)
            panel.level = .screenSaver
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            let top = mainHeight - screen.frame.maxY
            let marks = elements.enumerated().map { index, element in
                (index + 1, CGPoint(x: element.frame.minX - screen.frame.minX, y: element.frame.minY - top))
            }.filter { CGRect(origin: .zero, size: screen.frame.size).contains($0.1) }
            panel.contentView = NSHostingView(rootView: Marks(marks: marks))
            panel.setFrame(screen.frame, display: true)
            panel.orderFrontRegardless()
            return panel
        }
    }

    func hide() {
        panels.forEach { $0.orderOut(nil) }
        panels = []
    }

    private struct Marks: View {
        let marks: [(Int, CGPoint)]
        var body: some View {
            ZStack {
                ForEach(marks, id: \.0) { number, point in
                    Text("\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(.black)
                        .padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Color(red: 1, green: 0.8, blue: 0.3), in: .rect(cornerRadius: 4))
                        .position(x: point.x + 8, y: point.y + 6)
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity).ignoresSafeArea()
        }
    }
}
