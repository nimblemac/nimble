import Foundation
import NimbleCore

/// Knows which AI is connected and hands out its key only at the moment of a request.
actor AIHub {
    private let vault: Vault
    let chatGPT: ChatGPTAccount
    let claude = ClaudeCode()
    let local = LocalAI()

    init(vault: Vault = .main) {
        self.vault = vault
        chatGPT = ChatGPTAccount(vault: vault)
    }

    nonisolated var connection: AIConnection? {
        let saved = try? vault.value(.connection, as: AIConnection.self) // Kept beside the key, so no other app can redirect it.
        return saved?.provider == .claudeCode && !isDeveloper ? nil : saved
    }

    /// ChatGPT, for when Nimble's own AI gets stuck. Only there when the person connected it for that.
    nonisolated var helper: AIConnection? { connection?.provider == .nimble ? try? vault.value(.helper, as: AIConnection.self) : nil }

    // MARK: Developer mode

    /// A new code in a later version switches this off again.
    nonisolated var isDeveloper: Bool {
        guard let right = AppSetup.current.developerCode else { return false }
        return (try? vault.text(.developer)) == right
    }

    func unlock(_ code: String) throws -> Bool {
        guard let right = AppSetup.current.developerCode, DeveloperCode.isRight(code, for: right) else { return false }
        try vault.save(Data(right.utf8), as: .developer)
        return true
    }

    func lock() async throws {
        if connection?.provider == .claudeCode { try vault.remove(.connection) }
        try vault.remove(.developer)
        await claude.stop()
    }

    func connectClaude() async throws -> AIConnection {
        guard isDeveloper, let base = AIProvider.claudeCode.defaultBase, let model = ClaudeCode.models.first?.id else { throw AIProblem.notConnected }
        _ = try await claude.ask([.person("Reply with only: ok", picture: nil)], model: model, instructions: "Reply briefly.")
        try vault.remove(.aiKey)
        return try save(.init(provider: .claudeCode, base: base, model: model))
    }

    /// Nothing to sign in to. The files are already on this Mac.
    func connectNimble() async throws -> AIConnection {
        guard ModelStore.isReady, let base = AIProvider.nimble.defaultBase else { throw AIProblem.localMissing }
        if let old = connection, old.provider == .chatGPT { try vault.save(value: old, as: .helper) } // Stays, for when Nimble's own AI gets stuck.
        try vault.remove(.aiKey)
        return try save(.init(provider: .nimble, base: base, model: ModelStore.name))
    }

    /// Where to send a request right now, and the key for it. Starts Nimble's own AI when that is the one in use.
    func route(_ connection: AIConnection) async throws -> (connection: AIConnection, secret: String) {
        guard connection.provider == .nimble else { return (connection, try await secret(for: connection)) }
        let line = try await local.ready()
        return (AIConnection(provider: .nimble, base: line.base, model: connection.model), line.key)
    }

    func secret(for connection: AIConnection) async throws -> String {
        if connection.provider == .chatGPT { return try await chatGPT.accessToken() }
        if connection.provider == .claudeCode { return "" }
        guard let key = try vault.text(.aiKey) else { throw AIProblem.notConnected }
        return key
    }

    /// Checks the key with a free request before saving it.
    func connect(_ provider: AIProvider, key: String, base: URL, model: String?) async throws -> AIConnection {
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.contains(where: { $0.isWhitespace || $0.isNewline }) else { throw AIProblem.badKey }
        let found = try await models(provider, base: base, secret: key)
        guard let choice = model.flatMap({ $0.isEmpty ? nil : $0 }) ?? provider.pickModel(from: found) else { throw AIProblem.modelMissing }
        try vault.save(Data(key.utf8), as: .aiKey)
        return try save(.init(provider: provider, base: base, model: choice))
    }

    func connectChatGPT() async throws -> AIConnection {
        _ = try await chatGPT.signIn()
        guard let base = AIProvider.chatGPT.defaultBase else { throw AIProblem.notConnected }
        let found = try await models(.chatGPT, base: base, secret: try await chatGPT.accessToken())
        guard let choice = AIProvider.chatGPT.pickModel(from: found) else { throw AIProblem.planNotEligible }
        if connection?.provider == .nimble { // Nimble's own AI stays first.
            let helper = AIConnection(provider: .chatGPT, base: base, model: choice)
            try vault.save(value: helper, as: .helper)
            return helper
        }
        try vault.remove(.aiKey)
        return try save(.init(provider: .chatGPT, base: base, model: choice))
    }

    func models() async throws -> [AIModel] {
        guard let connection else { throw AIProblem.notConnected }
        if connection.provider == .claudeCode { return ClaudeCode.models }
        if connection.provider == .nimble { return [AIModel(id: ModelStore.name, name: ModelStore.name)] }
        return try await models(connection.provider, base: connection.base, secret: try await secret(for: connection))
    }

    func use(model: String) throws -> AIConnection {
        guard let connection else { throw AIProblem.notConnected }
        return try save(connection.using(model: model))
    }

    /// Returns false when ChatGPT couldn't confirm the sign-out.
    func dropHelper() async throws -> Bool {
        try vault.remove(.helper)
        return try await chatGPT.signOut()
    }

    /// Returns false when ChatGPT couldn't confirm the sign-out.
    func disconnect() async throws -> Bool {
        await claude.stop()
        await local.stop()
        try vault.remove(.connection)
        try vault.remove(.helper)
        try vault.remove(.aiKey)
        return try await chatGPT.signOut()
    }

    private func models(_ provider: AIProvider, base: URL, secret: String) async throws -> [AIModel] {
        let (data, status) = try await Web.send(AIWire.modelsRequest(provider, base: base, secret: secret))
        return try AIReader.models(data, status: status, provider: provider)
    }

    private func save(_ connection: AIConnection) throws -> AIConnection {
        try vault.save(value: connection, as: .connection)
        return connection
    }
}
