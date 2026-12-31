import AppKit
import SwiftUI

/// Polished metal lettering, as on the website.
struct Heading: View {
    let text: String
    var size = 52.0
    init(_ text: String, size: Double = 52) { self.text = text; self.size = size }
    var body: some View {
        Text(text).font(Brand.font(size, weight: 480, width: 118)).tracking(size * -0.045).lineHeight(.multiple(factor: 1.02))
            .foregroundStyle(Brand.chrome).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct Pill: ButtonStyle {
    var fill = Brand.coral
    var text = Brand.ink
    var height = 52.0
    @Environment(\.isEnabled) private var isEnabled
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(Brand.font(16, weight: 620)).foregroundStyle(text)
            .padding(.horizontal, height * 0.55).frame(height: height)
            .background(fill, in: .capsule)
            .overlay(Capsule().fill(.white.opacity(isOver ? 0.16 : 0)))
            .opacity(isEnabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .contentShape(.capsule).onHover { isOver = $0 }
            .animation(.easeOut(duration: 0.15), value: isOver)
    }
}

extension ButtonStyle where Self == Pill {
    static var main: Pill { Pill() }
    static var quiet: Pill { Pill(fill: Color.white.opacity(0.1), text: Brand.light, height: 40) }
}

/// Plain words that act like a link.
struct Link: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) { Text(title).underline(color: Brand.line).padding(.vertical, 6).contentShape(.rect) }
            .buttonStyle(.plain).foregroundStyle(Brand.light).pointerStyle(.link)
    }
}

/// A single line to type on, with no box around it.
struct Field: View {
    let label: String
    @Binding var text: String
    var isSecret = false
    var kind: NSTextContentType?
    var onSubmit = {}
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(label).font(Brand.font(14)).foregroundStyle(Brand.dim).accessibilityHidden(true)
            Group {
                if isSecret { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .textFieldStyle(.plain).font(Brand.font(20, weight: 480)).foregroundStyle(Brand.light)
            .textContentType(kind).autocorrectionDisabled().focused($isFocused).onSubmit(onSubmit)
            .accessibilityLabel(label).frame(height: 30)
            Rectangle().fill(isFocused ? Brand.coral : Brand.line).frame(height: isFocused ? 2 : 1).frame(height: 2, alignment: .top)
        }
        .contentShape(.rect).onTapGesture { isFocused = true }
        .animation(.easeOut(duration: 0.15), value: isFocused)
    }
}

/// One setting: what it is on the left, its control on the right, a hairline above.
struct Row<Control: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let control: Control
    init(_ title: String, _ detail: String = "", @ViewBuilder control: () -> Control) {
        self.title = title; self.detail = detail; self.control = control()
    }
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Brand.line.opacity(0.7)).frame(height: 1)
            HStack(alignment: .center, spacing: 28) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(Brand.font(18, weight: 540)).foregroundStyle(Brand.light)
                    if !detail.isEmpty { Text(detail).font(Brand.font(14)).foregroundStyle(Brand.dim).fixedSize(horizontal: false, vertical: true) }
                }.frame(maxWidth: .infinity, alignment: .leading)
                control
            }.padding(.vertical, 18)
        }
    }
}

extension Row where Control == EmptyView {
    init(_ title: String, _ detail: String = "") { self.init(title, detail) { EmptyView() } }
}

/// What went wrong, or what just worked.
struct Message: View {
    let model: AppModel
    var body: some View {
        let text = model.problem.isEmpty ? model.note : model.problem
        if !text.isEmpty {
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Circle().fill(model.problem.isEmpty ? Brand.light : Brand.coral).frame(width: 7, height: 7)
                Text(text).font(Brand.font(15, weight: 500)).foregroundStyle(Brand.light).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
            .onAppear { AccessibilityNotification.Announcement(text).post() }
            .id(text)
        }
    }
}
