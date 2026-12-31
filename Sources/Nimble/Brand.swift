import CoreText
import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xff) / 255, green: Double(hex >> 8 & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
}

/// The same colors, metal and typeface as the website.
enum Brand {
    static let ink = Color(hex: 0x040F0E)
    static let light = Color(hex: 0xF3F7F5)
    static let dim = Color(hex: 0x9FB3AD)
    static let coral = Color(hex: 0xFF5F4A)
    static let line = Color(hex: 0x48655E)
    static let green = Color(hex: 0x12443B)

    static let chrome = LinearGradient(stops: [.init(color: .white, location: 0.12), .init(color: Color(hex: 0xB9C8C4), location: 0.4),
                                               .init(color: Color(hex: 0x5F7770), location: 0.53), .init(color: Color(hex: 0xE9F1EE), location: 0.6),
                                               .init(color: Color(hex: 0xA5B7B2), location: 0.88)], startPoint: .top, endPoint: .bottom)
    static let bar = LinearGradient(stops: [.init(color: Color(hex: 0x1B3833), location: 0), .init(color: Color(hex: 0x0A1C1A), location: 0.45),
                                            .init(color: Color(hex: 0x06110F), location: 1)], startPoint: .top, endPoint: .bottom)

    private static let face: CTFontDescriptor? = Bundle.main.url(forResource: "mona-sans", withExtension: "woff2")
        .flatMap { (CTFontManagerCreateFontDescriptorsFromURL($0 as CFURL) as? [CTFontDescriptor])?.first }
    private static let weightAxis = 2_003_265_652, widthAxis = 2_003_072_104

    static func font(_ size: Double, weight: Double = 430, width: Double = 106) -> Font {
        guard let face else { return .system(size: size, weight: weight > 500 ? .semibold : .regular) }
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
    var stroke = Brand.light
    var dot = Brand.coral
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
                .fill(LinearGradient(colors: [Color(hex: 0x1B4A41), Brand.ink], startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
            Mark().frame(width: 460, height: 460)
        }.frame(width: 1024, height: 1024)
    }
}

struct Logo: View {
    var body: some View {
        HStack(spacing: 36) {
            Mark(stroke: Brand.green).frame(width: 150, height: 150)
            Text("nimble").font(.system(size: 150, weight: .semibold, design: .rounded)).tracking(-5)
                .foregroundStyle(Brand.ink)
        }.padding(60)
    }
}
