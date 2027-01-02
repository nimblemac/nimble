import Foundation
import NimbleCore

/// Runs Nimble's own AI on this Mac. Only Nimble can talk to it, and nothing it reads leaves the Mac.
actor LocalAI {
    struct Line: Sendable { let base: URL; let key: String }

    private struct Running { let process: Process; let line: Line }
    private var running: Running?
    private var starting: Task<Running, Error>?
    private var expiry: Task<Void, Never>?
    private var hasReadInstructions = false
    /// Goes up with every stop, so a start that finishes too late is thrown away.
    private var stops = 0
    private static let pidKey = "localAIProcess"
    private static let longestStart: Duration = .seconds(120)
    private static let startCheck: Duration = .milliseconds(200)
    /// It holds several gigabytes of memory, so it goes when nobody has needed it for a while.
    private static let idleLimit: Duration = .seconds(600)
    private static let contextLength = 8192
    /// It only notices that a request was dropped between two parts, so smaller parts let the next one start sooner.
    private static let readingPart = 512

    /// Starts it when needed. Everyone who asks meanwhile waits for the same start.
    func ready() async throws -> Line {
        stayAwake()
        if let running, running.process.isRunning { return running.line }
        running = nil
        hasReadInstructions = false
        let start = starting ?? Task { try await Self.start() }
        starting = start
        let before = stops
        defer { if stops == before { starting = nil } }
        let started = try await start.value
        guard stops == before else { started.process.terminate(); throw AIProblem.localStopped }
        running = started
        return started.line
    }

    /// Reading the instructions takes a few seconds once. Done here, the first request skips it.
    func warmUp(instructions: String, again: Bool = false) async {
        guard let line = try? await ready(), again || !hasReadInstructions else { return }
        hasReadInstructions = true
        let connection = AIConnection(provider: .nimble, base: line.base, model: ModelStore.name)
        guard let request = try? AIWire.request(connection, secret: line.key, instructions: instructions, turns: [.person("Reply with done=true and no actions.", picture: nil)]) else { return }
        _ = try? await Web.send(request)
    }

    func stop() {
        expiry?.cancel()
        starting?.cancel()
        starting = nil
        stops += 1
        running?.process.terminate()
        running = nil
        UserDefaults.standard.removeObject(forKey: Self.pidKey)
    }

    private func stayAwake() {
        expiry?.cancel()
        expiry = Task { try? await Task.sleep(for: Self.idleLimit); if !Task.isCancelled { stop() } }
    }

    /// For when Nimble quits, or crashed last time. Only ever stops Nimble's own helper.
    nonisolated static func stopLeftover() {
        let pid = pid_t(UserDefaults.standard.integer(forKey: pidKey))
        UserDefaults.standard.removeObject(forKey: pidKey)
        guard pid > 1, let program else { return }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0, String(cString: path) == program.resolvingSymlinksInPath().path else { return }
        kill(pid, SIGTERM)
    }

    // MARK: Starting

    private nonisolated static var program: URL? {
        #if NIMBLE_TOOLS
        if let path = ProcessInfo.processInfo.environment["NIMBLE_RUNNER"] { return URL(fileURLWithPath: path) }
        #endif
        let inApp = Bundle.main.bundleURL.appending(path: "Contents/Helpers/ai/llama-server")
        return FileManager.default.isExecutableFile(atPath: inApp.path) ? inApp : nil
    }

    private static func start() async throws -> Running {
        guard let program, let files = ModelStore.files else { throw AIProblem.localMissing }
        stopLeftover()
        let port = try freePort(), key = UUID().uuidString + UUID().uuidString
        guard let base = URL(string: "http://127.0.0.1:\(port)/v1"), let health = URL(string: "http://127.0.0.1:\(port)/health") else { throw AIProblem.localStopped }
        let task = Process()
        task.executableURL = program
        task.arguments = ["-m", files.model.path, "--mmproj", files.vision.path, "--host", "127.0.0.1", "--port", String(port), "-c", String(contextLength), "-b", String(readingPart),
                          "-np", "1", "-ngl", "99", "--jinja", "--offline", "--no-webui", "--no-slots", "--cache-ram", "0"]
        // The key goes in the environment, because other programs can read a command line.
        task.environment = ["LLAMA_API_KEY": key, "HOME": NSTemporaryDirectory(), "TMPDIR": NSTemporaryDirectory()]
        task.standardInput = FileHandle.nullDevice
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice // Its log could hold what was on the screen.
        do { try task.run() } catch { throw AIProblem.localStopped }
        UserDefaults.standard.set(Int(task.processIdentifier), forKey: pidKey)
        let deadline = ContinuousClock.now + longestStart
        do {
            while ContinuousClock.now < deadline, task.isRunning {
                if let reply = try? await Web.send(URLRequest(url: health, timeoutInterval: 2)), reply.status == 200 {
                    return Running(process: task, line: Line(base: base, key: key))
                }
                try await Task.sleep(for: startCheck)
            }
        } catch { task.terminate(); throw error }
        task.terminate()
        throw AIProblem.localStopped
    }

    /// Asks macOS for a port nobody is using.
    private static func freePort() throws -> UInt16 {
        let handle = socket(AF_INET, SOCK_STREAM, 0)
        guard handle >= 0 else { throw AIProblem.localStopped }
        defer { close(handle) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        var size = socklen_t(MemoryLayout<sockaddr_in>.size)
        let isBound = withUnsafeMutablePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(handle, $0, size) == 0 && getsockname(handle, $0, &size) == 0 }
        }
        guard isBound else { throw AIProblem.localStopped }
        return UInt16(bigEndian: address.sin_port)
    }
}
