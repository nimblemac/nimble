import SwiftUI

/// The bar when it lives in the notch. Its window never moves or resizes. Only this shape does, so the motion stays smooth.
struct NotchBar<Leading: View, Trailing: View, Content: View>: View {
    let notch: CGSize
    let isOpen: Bool
    /// Reports the size it is heading for, so clicks beside it reach the app behind.
    let onResize: (CGSize) -> Void
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let content: Content
    @State private var contentHeight: CGFloat = 40
    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static var openWidth: Double { 392 }
    private static var ear: Double { 38 }

    private var size: CGSize {
        isOpen ? CGSize(width: Self.openWidth, height: notch.height + contentHeight) : CGSize(width: notch.width + Self.ear * 2, height: notch.height)
    }
    private var flare: Double { isOpen ? 10 : 6 }
    private var shape: NotchShape { NotchShape(flare: flare, corner: isOpen ? 26 : 11) }
    /// A little life when it opens, none when it closes.
    private var motion: Animation {
        if reducesMotion { return .easeOut(duration: 0.15) }
        return isOpen ? .spring(response: 0.42, dampingFraction: 0.8) : .spring(response: 0.36, dampingFraction: 1)
    }

    var body: some View {
        ZStack(alignment: .top) {
            // A screen's black always glows a little next to the real notch. Easing away from black, with a thin edge, makes that look meant.
            shape.fill(.black)
            shape.fill(LinearGradient(colors: [.clear, .white.opacity(0.075)], startPoint: .top, endPoint: .bottom)).opacity(isOpen ? 1 : 0)
            shape.stroke(LinearGradient(colors: [.clear, .white.opacity(isOpen ? 0.2 : 0.12)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            content
                .padding(.horizontal, 28).padding(.top, 4).padding(.bottom, 17)
                .frame(width: Self.openWidth, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { contentHeight = $0 }
                .scaleEffect(isOpen || reducesMotion ? 1 : 0.88, anchor: .top)
                .blur(radius: isOpen || reducesMotion ? 0 : 7)
                .opacity(isOpen ? 1 : 0)
                .animation(isOpen ? .easeOut(duration: 0.24).delay(0.07) : .easeOut(duration: 0.12), value: isOpen)
                .offset(y: notch.height)
                .allowsHitTesting(isOpen)
                .accessibilityHidden(!isOpen)
            HStack(spacing: 0) {
                leading
                Spacer(minLength: 0)
                HStack(spacing: 7) { trailing }
                    .opacity(isOpen ? 1 : 0).allowsHitTesting(isOpen).accessibilityHidden(!isOpen)
            }
            .padding(.leading, flare + (isOpen ? 13 : 4)).padding(.trailing, flare + (isOpen ? 13 : 4))
            .frame(width: size.width, height: notch.height)
        }
        .frame(width: size.width, height: size.height, alignment: .top)
        .clipShape(shape)
        .contentShape(shape)
        .shadow(color: .black.opacity(isOpen ? 0.32 : 0), radius: 14, y: 6)
        .animation(motion, value: size)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: size, initial: true) { onResize(size) }
    }
}
