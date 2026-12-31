import SwiftUI
import WebKit

/// The website's own spinning chrome N, loaded from inside the app. It has no internet access.
struct MetalMark: NSViewRepresentable {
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
        if let page = Self.page { view.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent()) }
        return view
    }
    func updateNSView(_ view: WKWebView, context: Context) {}
}
