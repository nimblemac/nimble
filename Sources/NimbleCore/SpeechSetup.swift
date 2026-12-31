/// Gets the Mac's speech files ready. macOS can briefly say they're missing when they aren't,
/// and on some Macs they really have to be downloaded, so one "no" is never the final answer.
public struct SpeechSetup: Sendable {
    public static let maxTries = 4

    let isReady: @Sendable () async -> Bool
    let claim: @Sendable () async throws -> Void
    let download: @Sendable () async throws -> Void
    let pause: @Sendable (_ attempt: Int) async throws -> Void

    public init(isReady: @escaping @Sendable () async -> Bool,
                claim: @escaping @Sendable () async throws -> Void,
                download: @escaping @Sendable () async throws -> Void,
                pause: @escaping @Sendable (_ attempt: Int) async throws -> Void) {
        self.isReady = isReady
        self.claim = claim
        self.download = download
        self.pause = pause
    }

    /// True once the files can be used. The last problem is thrown if they never can.
    public func run() async throws -> Bool {
        if await isReady() { return true }
        var problem: Error?
        for attempt in 1...Self.maxTries {
            do { try await claim() } catch { problem = error }
            if await isReady() { return true }
            do { try await download(); problem = nil } catch { problem = error }
            if await isReady() { return true }
            if attempt < Self.maxTries { try await pause(attempt) }
        }
        if let problem { throw problem }
        return false
    }
}
