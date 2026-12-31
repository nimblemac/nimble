import SwiftUI

/// The outline of the notch bar. It curves out where it meets the top of the screen, like the real notch, and every part can animate.
struct NotchShape: Shape {
    var flare: Double
    var corner: Double

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(flare, corner) }
        set { (flare, corner) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        let flare = min(max(flare, 0), rect.height / 2), corner = min(max(corner, 0), rect.height - flare, rect.width / 2 - flare)
        let left = rect.minX + flare, right = rect.maxX - flare
        return Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: left, y: rect.minY + flare), control: CGPoint(x: left, y: rect.minY))
            path.addLine(to: CGPoint(x: left, y: rect.maxY - corner))
            // Eases into the curve, the way Apple's rounded corners do.
            path.addCurve(to: CGPoint(x: left + corner, y: rect.maxY), control1: CGPoint(x: left, y: rect.maxY - corner * 0.38),
                          control2: CGPoint(x: left + corner * 0.38, y: rect.maxY))
            path.addLine(to: CGPoint(x: right - corner, y: rect.maxY))
            path.addCurve(to: CGPoint(x: right, y: rect.maxY - corner), control1: CGPoint(x: right - corner * 0.38, y: rect.maxY),
                          control2: CGPoint(x: right, y: rect.maxY - corner * 0.38))
            path.addLine(to: CGPoint(x: right, y: rect.minY + flare))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY), control: CGPoint(x: right, y: rect.minY))
            path.closeSubpath()
        }
    }
}
