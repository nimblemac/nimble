import SwiftUI

/// The same bar as on the website: the name on the left, three lines on the right that fold out the menu.
struct TopBar: View {
    static let height = 60.0
    private static let windowButtons = 88.0 // Room for the Mac's own close, hide and zoom buttons.
    @Bindable var model: AppModel
    @State private var isOver = false

    var body: some View {
        HStack {
            HStack(spacing: 9) {
                Mark(stroke: Brand.text).frame(width: 18, height: 18)
                Text("nimble").font(Brand.font(21, weight: 560, width: 112)).tracking(-0.9)
            }.accessibilityElement(children: .ignore).accessibilityLabel("Nimble")
            Spacer()
            DownloadPill(model: model)
            if model.page == .settings {
                Button { model.isMenuOpen.toggle() } label: {
                    ZStack { // The three lines turn into a cross while the menu is open.
                        ForEach(-1...1, id: \.self) { line in
                            Capsule().frame(width: 17, height: 2).opacity(model.isMenuOpen && line == 0 ? 0 : 1)
                                .rotationEffect(.degrees(model.isMenuOpen ? Double(line) * 45 : 0)).offset(y: model.isMenuOpen ? 0 : Double(line) * 7)
                        }
                    }
                        .frame(width: 40, height: 40).background(Glass(shape: Circle(), isLifted: isOver)).contentShape(.circle)
                }
                .buttonStyle(Springy()).onHover { isOver = $0 }
                .accessibilityLabel("Menu").accessibilityValue(model.isMenuOpen ? "Open" : "Closed")
            }
        }
        .foregroundStyle(Brand.text).padding(.leading, Self.windowButtons).padding(.trailing, 18).frame(height: Self.height)
    }
}

/// Folds out of the bar. The four things people look for most are big, the rest is small.
struct Menu: View {
    @Bindable var model: AppModel
    private static let big: [AppModel.Tab] = [.home, .ideas, .ai, .plan]
    private static let more: [AppModel.Tab] = [.voice, .privacy, .developer]

    var body: some View {
        HStack(alignment: .top, spacing: 30) {
            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(Self.big.enumerated()), id: \.element) { place, tab in item(tab, font: Brand.title, height: 48).rises(place) }
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(Self.more.enumerated()), id: \.element) { place, tab in item(tab, font: Brand.body, height: 34).rises(place + 2) }
                Rectangle().fill(Brand.line).frame(height: 1).padding(.vertical, 8)
                MenuItem(title: "Help and questions", font: Brand.body, height: 34) { close(); model.openPage("questions/") }
                MenuItem(title: "Log out", font: Brand.body, height: 34) { close(); model.logOut() }
            }.frame(width: 210).padding(.top, 7)
        }
        .padding(.horizontal, 30).padding(.top, TopBar.height + 8).padding(.bottom, 26)
        .background(.white, in: .rect(bottomLeadingRadius: 30, bottomTrailingRadius: 30, style: .continuous))
        .shadow(color: Brand.shade.opacity(0.22), radius: 40, y: 18)
        .accessibilityElement(children: .contain).accessibilityLabel("Menu")
    }

    private func item(_ tab: AppModel.Tab, font: Font, height: Double) -> some View {
        MenuItem(title: tab.rawValue, isPicked: model.tab == tab, font: font, height: height) { model.show(tab) }
    }
    private func close() { model.isMenuOpen = false }
}

private struct MenuItem: View {
    let title: String
    var isPicked = false
    let font: Font
    let height: Double
    let action: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: action) {
            Text(title).font(font).lineLimit(1).foregroundStyle(isPicked || isOver ? Brand.accent : Brand.text)
                .offset(x: isOver ? 5 : 0).animation(Motion.spring, value: isOver)
                .frame(maxWidth: .infinity, minHeight: height, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(Springy()).onHover { isOver = $0 }.accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}
