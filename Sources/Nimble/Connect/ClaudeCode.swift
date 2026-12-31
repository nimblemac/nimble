import Foundation
import NimbleCore

/// Developer mode only: asks the Claude app already signed in on this Mac. Nimble never sees that sign-in.
actor ClaudeCode {
    private struct Line { let process: Process; let input: FileHandle; let output: FileHandle; let model: String; let instructions: String }
    static let models = [AIModel(id: "sonnet", name: "Sonnet"), AIModel(id: "haiku", name: "Haiku (fastest)"), AIModel(id: "opus", name: "Opus")]
    /// Answers normally take one or two seconds. One that hangs is asked again soon, with more time.
    private static let patience: Duration = .seconds(10)
    private static let retryPatience: Duration = .seconds(30)
    private static let idleLimit: Duration = .seconds(300)
    private var spare: Line?
    private var expiry: Task<Void, Never>?

    /// Starting takes a second or two, so the next one is always started ahead of time.
    func warmUp(model: String, instructions: String) {
        if isReady(model, instructions) { return }
        stop()
        spare = try? start(model, instructions)
        expiry = Task { try? await Task.sleep(for: Self.idleLimit); if !Task.isCancelled { stop() } }
    }

    private func isReady(_ model: String, _ instructions: String) -> Bool {
        guard let spare else { return false }
        return spare.model == model && spare.instructions == instructions && spare.process.isRunning
    }

    func stop() {
        expiry?.cancel()
        spare?.process.terminate()
        spare = nil
    }

    func ask(_ turns: [AITurn], model: String, instructions: String, isRetry: Bool = false) async throws -> AIAnswer {
        let ready = isReady(model, instructions) ? spare : nil
        if ready != nil { spare = nil }
        let line = try ready ?? start(model, instructions)
        defer { line.process.terminate(); warmUp(model: model, instructions: instructions) }
        let clock = ContinuousClock(), deadline = clock.now + (isRetry ? Self.retryPatience : Self.patience)
        let watchdog = Task { try await Task.sleep(until: deadline, clock: clock); line.process.terminate() }
        defer { watchdog.cancel() }
        let result = try await withTaskCancellationHandler { try await answer(turns, on: line) } onCancel: { line.process.terminate() }
        try Task.checkCancellation()
        if let result { return result }
        throw clock.now >= deadline ? AIProblem.tooSlow : AIProblem.busy
    }

    private func answer(_ turns: [AITurn], on line: Line) async throws -> AIAnswer? {
        let (text, picture) = turns.asOneMessage
        let image: [[String: Any]] = picture.map {
            [["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": $0.base64EncodedString()]]]
        } ?? []
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": image + [["type": "text", "text": text]]]]
        do { try line.input.write(contentsOf: JSONSerialization.data(withJSONObject: message) + Data("\n".utf8)) } catch { return nil }
        for try await row in line.output.bytes.lines {
            guard let event = try? JSONSerialization.jsonObject(with: Data(row.utf8)) as? [String: Any],
                  event["type"] as? String == "result" else { continue }
            let words = event["result"] as? String ?? ""
            guard event["is_error"] as? Bool != true else {
                throw words.localizedCaseInsensitiveContains("log") ? AIProblem.claudeSignedOut : AIProblem.busy
            }
            let usage = event["usage"] as? [String: Any] ?? [:]
            let tokens = ["input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]
                .reduce(0) { $0 + (usage[$1] as? Int ?? 0) }
            return AIAnswer(text: words, tokens: tokens)
        }
        return nil
    }

    private func start(_ model: String, _ instructions: String) throws -> Line {
        guard let program = Self.locate() else { throw AIProblem.claudeMissing }
        let task = Process(), stdin = Pipe(), stdout = Pipe()
        task.executableURL = program
        task.arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--verbose",
                          "--model", model, "--effort", "low", "--tools", "", "--setting-sources", "", "--strict-mcp-config",
                          "--disable-slash-commands", "--no-session-persistence", "--system-prompt", instructions]
        // An API key in the environment would be billed separately, so leave it out.
        task.environment = ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("ANTHROPIC_") && !$0.key.hasPrefix("CLAUDE") }
        task.currentDirectoryURL = FileManager.default.temporaryDirectory
        task.standardInput = stdin
        task.standardOutput = stdout
        task.standardError = FileHandle.nullDevice
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1) // A stopped helper must not take Nimble down.
        try task.run()
        return Line(process: task, input: stdin.fileHandleForWriting, output: stdout.fileHandleForReading, model: model, instructions: instructions)
    }

    private static func locate() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let fixed = [home.appending(path: ".local/bin/claude"), URL(fileURLWithPath: "/opt/homebrew/bin/claude"), URL(fileURLWithPath: "/usr/local/bin/claude")]
        let versions = children(home.appending(path: "Library/Application Support/Claude/claude-code"))
            .sorted { $0.lastPathComponent.compare($1.lastPathComponent, options: .numeric) == .orderedDescending }
        let inApp = versions.flatMap { [$0] + children($0) }.map { $0.appending(path: "claude.app/Contents/MacOS/claude") }
        return (fixed + inApp).first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    private static func children(_ folder: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }
}
