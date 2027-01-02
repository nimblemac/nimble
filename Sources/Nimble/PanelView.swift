import NimbleCore
import SwiftUI

/// Everything the bar shows, kept separate so each state can be checked as a picture.
struct BarState {
    var mode = Controller.Mode.off
    var status = ""
    var heard = ""
    var level = 0.0
    var question: String?
    var why = ""
    var facts = ""
    var needsSignIn = false
    var offersHelp = false
    var isTyping = false
    /// Set when the bar lives in the notch.
    var notch: CGSize?
    var isOpen = true
}

struct BarActions {
    var toggle = {}, stop = {}, dismiss = {}, signIn = {}, showTyping = {}
    var answer: (Bool) -> Void = { _ in }
    var submit: (String) -> Void = { _ in }
    var resize: (CGSize) -> Void = { _ in }
}

struct PanelView: View {
    let controller: Controller
    var notch: Notch?
    let pointer: PointerWatch
    let onResize: (CGSize) -> Void
    let onType: () -> Void
    let onSetUp: () -> Void
    @State private var isTyping = false
    @State private var isHovering = false
    /// A new message stays just long enough to read, then only the voice waves are left beside the notch.
    @State private var hasNews = false
    @State private var isSpeaking = false
    private static let wordsTime: Duration = .seconds(2)
    private static let tuckTime: Duration = .milliseconds(350)
    private static let hoverPause: Duration = .milliseconds(180)
    private static let quietNews: Set<String> = ["Microphone off.", "Stopped.", "Listening."]

    private var isOpen: Bool {
        guard notch != nil else { return true }
        return isBusy || isTyping || isHovering || hasNews || isSpeaking || controller.pending != nil
    }
    private var isBusy: Bool { controller.mode == .working || controller.mode == .confirming }
    private var news: [String] { [controller.status, controller.why, isBusy ? "busy" : ""] }
    private var isQuiet: Bool {
        controller.why.isEmpty && (Self.quietNews.contains(controller.status) || controller.status.hasSuffix("to talk") || controller.status.hasPrefix("Sound is on"))
    }

    var body: some View {
        BarView(state: BarState(mode: controller.mode, status: controller.status, heard: controller.heard,
                                level: controller.level, question: controller.pending?.summary,
                                why: controller.why, facts: controller.facts,
                                needsSignIn: controller.needsSignIn, offersHelp: controller.offersHelp, isTyping: isTyping, notch: notch?.size, isOpen: isOpen),
                actions: BarActions(toggle: controller.toggleListening, stop: controller.stop, dismiss: controller.dismissDetails, signIn: onSetUp,
                                    showTyping: { isTyping.toggle(); if isTyping { onType() } },
                                    answer: controller.respond,
                                    submit: { controller.type($0); isTyping = false }, resize: onResize))
            .modifier(Floating(isOn: notch == nil, onResize: onResize))
            .onHover { _ in pointer.check() }
            .task(id: pointer.isInside) { // Passing by on the way to a menu doesn't open it.
                try? await Task.sleep(for: Self.hoverPause)
                guard !Task.isCancelled, isHovering != pointer.isInside else { return }
                isHovering = pointer.isInside
                if !isHovering { await tidy() }
            }
            .task(id: news) {
                guard !isQuiet else { hasNews = false; return }
                hasNews = true
                guard !isBusy, await Self.wait(.seconds(ReadingTime.seconds(for: controller.status, why: controller.why))) else { return }
                hasNews = false
                await tidy()
            }
            .task(id: controller.heard) {
                guard controller.mode == .listening, !controller.heard.isEmpty else { isSpeaking = false; return }
                isSpeaking = true
                guard await Self.wait(Self.wordsTime) else { return }
                isSpeaking = false
                await tidy()
            }
    }

    /// Cleans up once the bar is closed, so nothing changes while someone is still reading.
    private func tidy() async {
        guard await Self.wait(Self.tuckTime), !hasNews, !isSpeaking, !isHovering else { return }
        controller.settle()
    }

    private static func wait(_ time: Duration) async -> Bool {
        do { try await Task.sleep(for: time); return true } catch { return false }
    }
}

/// At the bottom of the screen the window is exactly as big as the bar.
private struct Floating: ViewModifier {
    let isOn: Bool
    let onResize: (CGSize) -> Void
    func body(content: Content) -> some View {
        if isOn { content.fixedSize().onGeometryChange(for: CGSize.self, of: \.size, action: onResize) } else { content }
    }
}

struct BarView: View {
    let state: BarState
    let actions: BarActions
    @State private var typed = ""
    @FocusState private var isFocused: Bool
    private static let width = 300.0
    private var words: Color { state.notch == nil ? Brand.text : .white }
    private var glow: Color { state.notch == nil ? Brand.accent : Brand.bright }

    var body: some View {
        if let notch = state.notch { inNotch(notch) } else { floating }
    }

    /// Black like the notch itself, so it looks like one piece. The camera is in the middle, so buttons go beside it.
    private func inNotch(_ notch: CGSize) -> some View {
        NotchBar(notch: notch, isOpen: state.isOpen, onResize: actions.resize) { markButton } trailing: { trailing } content: {
            VStack(alignment: .leading, spacing: 10) {
                if let question = state.question { confirmation(question) } else if hasDetails { details }
                Group { if state.isTyping { field } else { message.contentTransition(.opacity).animation(.easeOut(duration: 0.16), value: state.status) } }
                    .padding(.horizontal, state.question != nil || hasDetails ? 5 : 0)
            }
        }
        .buttonStyle(.plain)
        .font(Brand.font(14, weight: 520))
        .foregroundStyle(words)
    }

    private var markButton: some View {
        Button(action: actions.toggle) { Mark(stroke: tint).frame(width: 17, height: 17).padding(5).contentShape(.rect) }
            .accessibilityLabel(state.mode == .off ? "Start listening" : "Turn microphone off")
    }

    private var floating: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let question = state.question { confirmation(question) } else if hasDetails { details }
            HStack(spacing: 9) {
                markButton
                if state.isTyping { field } else { message }
                trailing
            }.frame(minHeight: 26)
        }
        .buttonStyle(.plain)
        .font(Brand.font(13, weight: 520))
        .foregroundStyle(words)
        .padding(.horizontal, 9).padding(.vertical, 6)
        .frame(width: Self.width)
        .background(Color.white, in: shape)
        .overlay(shape.strokeBorder(Brand.line))
    }

    private var shape: RoundedRectangle { .init(cornerRadius: isTall ? 16 : 19, style: .continuous) }
    private var hasDetails: Bool { !state.why.isEmpty }
    private var isTall: Bool { state.question != nil || hasDetails }

    private var details: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 9) {
                Text(state.why).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                if state.offersHelp { Button(action: actions.signIn) { choice("Try this with ChatGPT?", glow, state.notch == nil ? .white : .black) } }
            }.frame(maxWidth: .infinity, alignment: .leading)
            Button(action: actions.dismiss) { Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).padding(4).contentShape(.rect) }
                .foregroundStyle(words.opacity(0.7)).accessibilityLabel("Close")
        }.padding(.horizontal, 5).padding(.top, 6)
    }

    private var tint: Color { state.mode == .off || state.mode == .resting ? words.opacity(0.6) : words }

    private var message: some View {
        Text(state.mode == .listening && !state.heard.isEmpty && !hasDetails ? state.heard : state.status)
            .lineLimit(2).fixedSize(horizontal: false, vertical: true).help(state.status)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var field: some View {
        TextField("What do you need?", text: $typed).textFieldStyle(.plain).focused($isFocused)
            .onAppear { isFocused = true }
            .onSubmit { if !typed.isEmpty { actions.submit(typed) }; typed = "" }
            .onExitCommand(perform: actions.showTyping)
    }

    @ViewBuilder private var trailing: some View {
        if state.mode == .listening { Wave(level: state.level, color: glow) }
        if !state.isOpen { // Tucked away: only the waves, in the corner.
        } else if state.needsSignIn {
            Button("Set up", action: actions.signIn).foregroundStyle(glow)
        } else if state.mode == .working || state.mode == .confirming {
            Button(action: actions.stop) { Image(systemName: "stop.fill").padding(6).contentShape(.rect) }
                .foregroundStyle(glow).accessibilityLabel("Stop")
        } else {
            Button(action: actions.showTyping) { Image(systemName: "keyboard").padding(4).contentShape(.rect) }
                .foregroundStyle(words.opacity(0.7)).accessibilityLabel("Type instead")
        }
    }

    private func confirmation(_ question: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(question).font(Brand.font(14, weight: 620)).fixedSize(horizontal: false, vertical: true)
            if !state.facts.isEmpty { Text(state.facts).foregroundStyle(words.opacity(0.8)).fixedSize(horizontal: false, vertical: true) }
            HStack(spacing: 8) {
                Button { actions.answer(true) } label: { choice("Yes, do it", glow, state.notch == nil ? .white : .black) }
                Button { actions.answer(false) } label: { choice("No", words.opacity(0.14), words) }
            }
        }.padding(.horizontal, 5).padding(.top, 6)
    }

    private func choice(_ label: String, _ fill: Color, _ text: Color) -> some View {
        Text(label).foregroundStyle(text).padding(.horizontal, 12).padding(.vertical, 5).background(fill, in: .capsule)
    }
}

/// Moves with your voice, so you can see it hears you.
struct Wave: View {
    let level: Double
    var bars = 4
    var height = 16.0
    var color = Brand.accent
    private static let shape = [0.5, 1.0, 0.7, 0.4]
    var body: some View {
        let thick = height * 0.1 + 0.9
        HStack(spacing: thick) {
            ForEach(0..<bars, id: \.self) { index in
                Capsule().fill(color).frame(width: thick, height: thick + (height - thick) * min(1, level * 12) * Self.shape[index % Self.shape.count])
            }
        }.frame(width: thick * Double(bars * 2 - 1), height: height).animation(.easeOut(duration: 0.1), value: level).accessibilityHidden(true)
    }
}
