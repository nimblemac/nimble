import Foundation
import NimbleCore

/// Where sign-ins and AI keys are kept, encrypted. Passwords are never saved anywhere.
struct Vault: Sendable {
    enum Item: String, CaseIterable { case session, plan, chatGPT, chatGPTClient, aiKey, connection, helper, host, developer }

    private let box: SafeBox
    static let main = Vault(service: Bundle.main.bundleIdentifier ?? "nimble")

    init(service: String) { box = SafeBox(folder: .applicationSupportDirectory.appending(path: service)) }

    func data(_ item: Item) throws -> Data? { try box.data(item.rawValue) }
    func save(_ data: Data, as item: Item) throws { try box.save(data, as: item.rawValue) }
    func remove(_ item: Item) throws { try box.remove(item.rawValue) }

    func value<T: Decodable>(_ item: Item, as type: T.Type = T.self) throws -> T? {
        try data(item).map { try JSONDecoder().decode(type, from: $0) }
    }
    func save<T: Encodable>(value: T, as item: Item) throws { try save(JSONEncoder().encode(value), as: item) }
    func text(_ item: Item) throws -> String? { try data(item).map { String(decoding: $0, as: UTF8.self) } }
}
