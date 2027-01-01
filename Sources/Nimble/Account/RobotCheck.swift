import AppKit
import WebKit

struct RobotProof: Encodable, Sendable { let captcha_token: String }

/// Lets a small page on our website check that a person is logging in. The window only shows when there is a box to tick.
@MainActor final class RobotCheck: NSObject, WKScriptMessageHandler, WKNavigationDelegate, NSWindowDelegate {
    private static let page = URL(string: "https://nimblemac.com/robot/")
    private static let quickLimit: Duration = .seconds(10), personLimit: Duration = .seconds(120)
    private static let size = NSSize(width: 360, height: 220)

    private var panel: NSPanel?
    private var limit: Task<Void, Never>?
    private var answer: CheckedContinuation<String, Never>?

    /// Nil when the check is off or can't load. The server decides whether that's allowed.
    static func proof() async -> RobotProof? {
        guard AppSetup.current.server?.host()?.hasSuffix(".supabase.co") == true, let page else { return nil }
        let check = RobotCheck()
        let token = await check.run(page)
        return token.isEmpty ? nil : RobotProof(captcha_token: token)
    }

    private func run(_ page: URL) async -> String {
        await withCheckedContinuation { continuation in
            answer = continuation
            let setup = WKWebViewConfiguration()
            setup.websiteDataStore = .nonPersistent()
            setup.userContentController.add(self, name: "robot")
            let web = WKWebView(frame: NSRect(origin: .zero, size: Self.size), configuration: setup)
            web.navigationDelegate = self
            let panel = NSPanel(contentRect: web.frame, styleMask: [.titled, .closable], backing: .buffered, defer: false)
            panel.title = "Nimble"
            panel.contentView = web
            panel.isReleasedWhenClosed = false
            panel.delegate = self
            panel.alphaValue = 0
            panel.ignoresMouseEvents = true
            panel.center()
            panel.orderBack(nil) // A page outside every window is put to sleep.
            self.panel = panel
            wait(Self.quickLimit)
            web.load(URLRequest(url: page, timeoutInterval: 10))
        }
    }

    private func wait(_ time: Duration) {
        limit?.cancel()
        limit = Task { [weak self] in
            try? await Task.sleep(for: time)
            if !Task.isCancelled { self?.finish("") }
        }
    }

    private func show() {
        wait(Self.personLimit)
        panel?.alphaValue = 1
        panel?.ignoresMouseEvents = false
        panel?.makeKeyAndOrderFront(nil)
    }

    private func finish(_ token: String) {
        guard let answer else { return }
        self.answer = nil
        limit?.cancel()
        (panel?.contentView as? WKWebView)?.configuration.userContentController.removeAllScriptMessageHandlers()
        panel?.delegate = nil
        panel?.close()
        panel = nil
        answer.resume(returning: token)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, message.frameInfo.securityOrigin.host == Self.page?.host(),
              let body = message.body as? [String: Any] else { return }
        if let token = body["token"] as? String { finish(token) } else if body["ask"] as? Bool == true { show() }
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.targetFrame?.isMainFrame == true else { return action.targetFrame == nil ? .cancel : .allow }
        return action.request.url?.host() == Self.page?.host() ? .allow : .cancel
    }
    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        guard response.isForMainFrame, let reply = response.response as? HTTPURLResponse, reply.statusCode != 200 else { return .allow }
        finish("")
        return .cancel
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finish("") }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finish("") }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish("") }
    func windowWillClose(_ notification: Notification) { finish("") }
}
