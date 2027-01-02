import SwiftUI

/// How things move in Nimble. All of it turns off when the Mac is set to reduce motion.
enum Motion {
    static let page = Animation.smooth(duration: 0.42)
    static let spring = Animation.spring(duration: 0.38, bounce: 0.34)
    static let step = 0.045 // Between one thing and the next when they come in together.

    /// A new page slides in a little from the right, and the old one fades away.
    static func turn(_ isCalm: Bool) -> AnyTransition {
        isCalm ? .opacity : .asymmetric(insertion: .offset(x: 34).combined(with: .opacity), removal: .opacity)
    }
}

/// Comes up into place, a moment after the one before it.
private struct Rising: ViewModifier {
    let place: Int
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @State private var isHere = false
    func body(content: Content) -> some View {
        content.opacity(isHere ? 1 : 0).offset(y: isHere || isCalm ? 0 : 14)
            .onAppear { withAnimation(isCalm ? nil : .smooth(duration: 0.5).delay(0.06 + Double(place) * Motion.step)) { isHere = true } }
    }
}

extension View {
    func rises(_ place: Int = 0) -> some View { modifier(Rising(place: place)) }
}
