import AppKit

/// The camera notch of a MacBook screen. Nil on Macs and monitors without one.
struct Notch: Equatable {
    let size: CGSize
    /// Middle of the notch along the top edge, in screen coordinates.
    let top: CGPoint

    @MainActor static var current: Notch? { NSScreen.screens.lazy.compactMap(Notch.init).first }

    init(size: CGSize, top: CGPoint) { self.size = size; self.top = top }

    init?(_ screen: NSScreen) {
        guard screen.safeAreaInsets.top > 0, let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea,
              right.minX > left.maxX else { return nil }
        size = CGSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
        top = CGPoint(x: (left.maxX + right.minX) / 2, y: screen.frame.maxY)
    }
}
