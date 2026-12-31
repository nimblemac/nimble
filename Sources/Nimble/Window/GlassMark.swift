import SwiftUI
import WebKit

/// The website's own glass N and green light, loaded from inside the app. It has no internet access.
struct GlassMark: NSViewRepresentable {
    /// Lights up for a moment when it appears.
    var isShining = false
    static var page: URL? { Bundle.main.url(forResource: "mark", withExtension: "html") }

    final class Guard: NSObject, WKNavigationDelegate {
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
            action.request.url?.isFileURL == true ? .allow : .cancel
        }
    }
    func makeCoordinator() -> Guard { Guard() }

    func makeNSView(context: Context) -> WKWebView {
        let setup = WKWebViewConfiguration()
        setup.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: setup)
        view.navigationDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        view.setAccessibilityElement(false)
        if let page = Self.page { view.loadFileURL(isShining ? URL(string: "#shine", relativeTo: page)?.absoluteURL ?? page : page, allowingReadAccessTo: page.deletingLastPathComponent()) }
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
}

/// Soft green light that melts into white, like the top of the website.
struct Glow: View {
    var strength = 0.5
    var body: some View {
        GeometryReader { area in
            EllipticalGradient(stops: [.init(color: Brand.mint.opacity(strength), location: 0), .init(color: Brand.mint.opacity(strength * 0.42), location: 0.45), .init(color: Brand.mint.opacity(0), location: 1)],
                               center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: area.size.width * 1.3, height: max(area.size.height * 0.9, 420)).position(x: area.size.width / 2, y: 0)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
