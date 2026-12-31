import Foundation

/// Public addresses built into the app. Nothing here is secret: private keys stay on the server.
struct AppSetup {
    let server: URL?
    let publicKey: String
    let site: URL
    /// Issued by OpenAI if they approve Nimble. Empty means people register from their own Mac.
    let chatGPTClient: String?
    let hasChatGPT: Bool
    let version: String
    /// Only a fingerprint. Empty switches developer mode off for good.
    let developerCode: String?

    static let current: AppSetup = {
        func value(_ key: String) -> String? {
            (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap { $0.isEmpty ? nil : $0 }
        }
        let server = value("NimbleServer").flatMap(URL.init(string:)).flatMap { $0.scheme == "https" ? $0 : nil }
        return AppSetup(server: server, publicKey: value("NimblePublicKey") ?? "",
                        site: value("NimbleSite").flatMap(URL.init(string:)) ?? URL(string: "https://nimble.invalid")!,
                        chatGPTClient: value("NimbleChatGPTClient"), hasChatGPT: value("NimbleChatGPT") == "on",
                        version: value("CFBundleShortVersionString") ?? "0",
                        developerCode: value("NimbleDeveloperCode"))
    }()
}
