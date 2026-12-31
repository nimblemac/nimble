import CoreText
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// White and green, with the same typeface, glass and light as the website. Green marks what matters most on a page, red is only for problems.
@MainActor
enum Brand {
    static let window = Color.white
    static let side = Color(hex: 0xF3F6F4)
    static let card = Color(hex: 0xF3F6F4)
    static let text = Color(hex: 0x17211E)
    static let soft = Color(hex: 0x52605B)
    static let accent = Color(hex: 0x1F6B58)
    /// The same green, bright enough to read on the black notch.
    static let bright = Color(hex: 0x7FD6BF)
    /// The light behind the glass.
    static let mint = Color(hex: 0x68CCAC)
    static let problem = Color(hex: 0xB3341F)
    static let shade = Color(hex: 0x14332B)
    static let line = shade.opacity(0.14)
    static let dot = Color(hex: 0xFF5F4A)
    static let iconTop = Color(hex: 0x1B4A41), iconBottom = Color(hex: 0x040F0E), logo = Color(hex: 0x12443B)

    private static let larger = 1.22

    // One headline on the home page, then three sizes, so it is always clear what to read first. Bold body text names things.
    static var headline: Font { font(44, weight: 480, width: 118) }
    static var title: Font { font(32, weight: 500, width: 116) }
    static var strong: Font { font(16, weight: 560) }
    static var body: Font { font(16) }
    static var small: Font { font(14) }

    private static let face: CTFontDescriptor? = Bundle.main.url(forResource: "mona-sans", withExtension: "woff2")
        .flatMap { (CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor])?.first }
    private static let weightAxis = 2_003_265_652, widthAxis = 2_003_072_104

    static func font(_ size: Double, weight: Double = 430, width: Double = 106) -> Font {
        let size = Preferences.shared.isLargeText ? size * larger : size
        guard let face else { return .system(size: size, weight: weight >= 540 ? .semibold : .regular) }
        let look = [kCTFontVariationAttribute: [weightAxis: weight, widthAxis: width]] as CFDictionary
        return Font(CTFontCreateWithFontDescriptor(CTFontDescriptorCreateCopyWithAttributes(face, look), size, nil))
    }
}

struct MarkStroke: Shape {
    static let tip = CGPoint(x: 0.88, y: 0.12)
    func path(in rect: CGRect) -> Path {
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        return Path { path in
            path.move(to: at(0.12, 0.86))
            path.addLine(to: at(0.30, 0.20))
            path.addLine(to: at(0.62, 0.84))
            path.addLine(to: at(0.78, 0.36))
        }
    }
}

struct Mark: View {
    var stroke = Color.white
    var dot = Brand.dot
    var body: some View {
        GeometryReader { area in
            let side = min(area.size.width, area.size.height)
            MarkStroke().stroke(stroke, style: .init(lineWidth: side * 0.15, lineCap: .round, lineJoin: .round))
            Circle().fill(dot).frame(width: side * 0.19)
                .position(x: MarkStroke.tip.x * side, y: MarkStroke.tip.y * side)
        }.aspectRatio(1, contentMode: .fit)
    }
}

struct AppIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(LinearGradient(colors: [Brand.iconTop, Brand.iconBottom], startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
            Mark().frame(width: 460, height: 460)
        }.frame(width: 1024, height: 1024)
    }
}

struct Logo: View {
    var body: some View {
        HStack(spacing: 36) {
            Mark(stroke: Brand.logo).frame(width: 150, height: 150)
            Text("nimble").font(.system(size: 150, weight: .semibold, design: .rounded)).tracking(-5)
                .foregroundStyle(Brand.iconBottom)
        }.padding(60)
    }
}
