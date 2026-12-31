import AppKit
import SwiftUI

struct Heading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(Brand.title).foregroundStyle(Brand.text)
            .fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
    }
}

/// The gray sentence under a heading.
struct Detail: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(Brand.body).foregroundStyle(Brand.soft).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }
}

/// One small thing per screen: what it is, what to do, and the buttons always in the same place at the bottom.
struct StepPage<Content: View, Buttons: View>: View {
    let title: String
    var detail = ""
    let model: AppModel
    var onBack: (() -> Void)?
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 8) {
                        Heading(title)
                        if !detail.isEmpty { Detail(detail) }
                    }
                    content
                    Message(model: model)
                }
                .frame(maxWidth: 520, alignment: .leading).frame(maxWidth: .infinity)
                .padding(.horizontal, 40).padding(.top, 44).padding(.bottom, 28)
            }.scrollBounceBehavior(.basedOnSize)
            Rectangle().fill(Brand.line).frame(height: 1)
            HStack(spacing: 18) {
                if let onBack { Button("Back", action: onBack).buttonStyle(.quiet).disabled(model.isBusy) }
                Spacer()
                buttons
            }.padding(.horizontal, 28).padding(.vertical, 18)
        }
    }
}

/// A normal Mac button, only bigger, so it is easy to hit.
struct Push: ButtonStyle {
    var fill = Brand.accent
    var words = Color.white
    var height = 42.0
    @Environment(\.isEnabled) private var isEnabled
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        configuration.label.font(Brand.strong).foregroundStyle(words)
            .padding(.horizontal, 20).frame(minHeight: height)
            .background(fill, in: shape)
            .overlay(shape.fill(.black.opacity(configuration.isPressed ? 0.18 : isOver ? 0.08 : 0)))
            .opacity(isEnabled ? 1 : 0.45).contentShape(shape).onHover { isOver = $0 }
    }
}

extension ButtonStyle where Self == Push {
    @MainActor static var main: Push { Push() }
    @MainActor static var quiet: Push { Push(fill: Brand.shade.opacity(0.1), words: Brand.text, height: 34) }
}

/// Plain words that act like a link.
struct Link: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View {
        Button(action: action) { Text(title).underline(color: Brand.soft).padding(.vertical, 6).contentShape(.rect) }
            .buttonStyle(.plain).foregroundStyle(Brand.text).pointerStyle(.link)
    }
}

/// A big, clearly outlined box to type in.
struct Field: View {
    let label: String
    @Binding var text: String
    var isSecret = false
    var kind: NSTextContentType?
    var startsFocused = false
    var onSubmit = {}
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(Brand.strong).foregroundStyle(Brand.text).accessibilityHidden(true)
            Group {
                if isSecret { SecureField("", text: $text) } else { TextField("", text: $text) }
            }
            .textFieldStyle(.plain).font(Brand.body).foregroundStyle(Brand.text)
            .textContentType(kind).autocorrectionDisabled().focused($isFocused).onSubmit(onSubmit)
            .accessibilityLabel(label).padding(.horizontal, 13).frame(minHeight: 44)
            .background(.white, in: .rect(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(isFocused ? Brand.accent : Brand.shade.opacity(0.5), lineWidth: isFocused ? 2 : 1))
        }
        .contentShape(.rect).onTapGesture { isFocused = true }
        .onAppear { if startsFocused { isFocused = true } }
    }
}

/// One of a few answers. A ring and a tick show which one is picked, not only a color.
struct Choice: View {
    let title: String
    var detail = ""
    let isPicked: Bool
    let action: () -> Void
    @State private var isOver = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle").font(Brand.body).foregroundStyle(isPicked ? Brand.accent : Brand.soft)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(Brand.strong)
                    if !detail.isEmpty { Text(detail).font(Brand.small).foregroundStyle(Brand.soft) }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(Brand.text).multilineTextAlignment(.leading).padding(.horizontal, 16).frame(minHeight: 54)
            .background(isPicked ? Brand.accent.opacity(0.1) : isOver ? Brand.shade.opacity(0.09) : Brand.card, in: shape)
            .overlay(shape.strokeBorder(isPicked ? Brand.accent : .clear, lineWidth: 2)).contentShape(shape)
        }
        .buttonStyle(.plain).onHover { isOver = $0 }
        .accessibilityElement(children: .combine).accessibilityAddTraits(isPicked ? [.isButton, .isSelected] : .isButton)
    }
}

/// Rows in one gray card, like System Settings.
struct Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Rectangle().fill(Brand.line).frame(height: 1).padding(.leading, 16) }
                    row
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.card, in: .rect(cornerRadius: 11, style: .continuous))
    }
}

/// One setting: what it is on the left, its control on the right.
struct Row<Control: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let control: Control
    init(_ title: String, _ detail: String = "", @ViewBuilder control: () -> Control) {
        self.title = title; self.detail = detail; self.control = control()
    }
    var body: some View {
        HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Brand.strong).foregroundStyle(Brand.text)
                if !detail.isEmpty { Text(detail).font(Brand.small).foregroundStyle(Brand.soft).fixedSize(horizontal: false, vertical: true) }
            }.frame(maxWidth: .infinity, alignment: .leading)
            control
        }.padding(.horizontal, 16).padding(.vertical, 13)
    }
}

extension Row where Control == EmptyView {
    init(_ title: String, _ detail: String = "") { self.init(title, detail) { EmptyView() } }
}

/// What went wrong, or what just worked.
struct Message: View {
    let model: AppModel
    var body: some View {
        let isProblem = !model.problem.isEmpty, text = isProblem ? model.problem : model.note
        if !text.isEmpty {
            Label(text, systemImage: isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(Brand.strong).foregroundStyle(isProblem ? Brand.problem : Brand.accent).fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                .onAppear { AccessibilityNotification.Announcement(text).post() }
                .id(text)
        }
    }
}
