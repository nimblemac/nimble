import CryptoKit
import Foundation
import Testing
@testable import NimbleCore

private let content = Data((0..<50_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
private func fingerprint(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

/// A pretend server. The address says how it behaves: "drops" cuts off halfway, "whole" ignores where to go on, "stalls" goes silent after 20,000 bytes, "gone" has no file.
private final class Server: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        let url = request.url!, kind = url.pathComponents[1]
        let start = kind == "whole" ? 0 : request.value(forHTTPHeaderField: "Range").flatMap { Int($0.dropFirst(6).prefix { $0 != "-" }) } ?? 0
        // "bytes=100-199" asks for a part, "bytes=100-" for the rest.
        let last = kind == "whole" ? nil : request.value(forHTTPHeaderField: "Range")?.split(separator: "-").dropFirst().first.flatMap { Int($0) }
        let status = kind == "gone" ? 404 : start > 0 || last != nil ? 206 : 200
        let reply = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: status == 206 ? ["Content-Range": "bytes \(start)-49999/50000"] : nil)!
        client?.urlProtocol(self, didReceive: reply, cacheStoragePolicy: .notAllowed)
        guard status != 404 else { client?.urlProtocolDidFinishLoading(self); return }
        let wanted = last.map { $0 + 1 } ?? content.count, end = kind == "drops" ? min(start + 2_000, wanted) : kind == "stalls" ? min(wanted, max(start, 20_000)) : wanted
        client?.urlProtocol(self, didLoad: content[start..<end])
        if kind == "stalls", end < wanted { return }
        if end < wanted {
            Thread.sleep(forTimeInterval: 0.1) // What was sent arrives before the line goes dead.
            client?.urlProtocol(self, didFailWithError: URLError(.networkConnectionLost))
        } else { client?.urlProtocolDidFinishLoading(self) }
    }
}

private func fetch(_ kind: String, hash: String = fingerprint(content), partly: Int = 0, pieces: Int = 3000) async throws -> Data {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let file = ModelFile(name: "ai.gguf", size: Int64(content.count), sha256: hash), setup = URLSessionConfiguration.ephemeral
    setup.protocolClasses = [Server.self]
    if partly > 0 {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try content.prefix(partly).write(to: file.partial(in: folder))
    }
    do { try await Downloader(setup: setup, pauses: [.zero, .zero], pieceSize: pieces).fetch(file, from: URL(string: "https://files.test/\(kind)")!, to: folder, progress: { _ in }) } catch {
        #expect(!FileManager.default.fileExists(atPath: folder.appending(path: file.name).path)) // Never a file that looks finished.
        throw error
    }
    return try Data(contentsOf: folder.appending(path: file.name))
}

@Test func downloadsTheWholeFile() async throws { #expect(try await fetch("normal") == content) }
@Test func goesOnAfterTheInternetDrops() async throws { #expect(try await fetch("drops") == content) }
@Test func goesOnAfterNimbleWasClosed() async throws { #expect(try await fetch("normal", partly: 12_345) == content) }
@Test func startsOverWhenTheServerCannotGoOn() async throws { #expect(try await fetch("whole", partly: 12_345) == content) }
@Test func oneLineAlsoWorks() async throws { #expect(try await fetch("normal", partly: 777, pieces: 60_000) == content) }
@Test func aWrongFileIsThrownAway() async { await #expect(throws: Downloader.Problem.damaged) { try await fetch("normal", hash: "0") } }
@Test func aMissingFileIsNotTriedForever() async { await #expect(throws: Downloader.Problem.refused(404)) { try await fetch("gone") } }

/// Stopped on the way, the unfinished file holds exactly the beginning of the real one.
@Test func whatArrivedIsKeptWithoutGaps() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), setup = URLSessionConfiguration.ephemeral
    defer { try? FileManager.default.removeItem(at: folder) }
    setup.protocolClasses = [Server.self]
    let file = ModelFile(name: "ai.gguf", size: Int64(content.count), sha256: fingerprint(content))
    let job = Task { try await Downloader(setup: setup, pauses: [.zero], pieceSize: 9000).fetch(file, from: URL(string: "https://files.test/stalls")!, to: folder, progress: { _ in }) }
    // The two whole pieces reach the disk first. The rest of the third needs a moment more.
    for _ in 0..<100 where ModelFile.length(of: file.partial(in: folder)) < 18_000 { try await Task.sleep(for: .milliseconds(50)) }
    try await Task.sleep(for: .milliseconds(700))
    job.cancel()
    _ = await job.result
    let kept = try Data(contentsOf: file.partial(in: folder))
    #expect(kept == content.prefix(kept.count))
    #expect(kept.count == 20_000)
}

@Test func onlyMacsThatCanRunItAreOffered() {
    let gigabyte: Int64 = 1_000_000_000
    #expect(ModelFit.problem(memory: 8 << 30, free: 500 * gigabyte, remaining: 8 * gigabyte) == .memory)
    #expect(ModelFit.problem(memory: 16 << 30, free: 10 * gigabyte, remaining: 8 * gigabyte) == .space(3 * gigabyte))
    #expect(ModelFit.problem(memory: 16 << 30, free: 20 * gigabyte, remaining: 8 * gigabyte) == nil)
    #expect(ModelFit.problem(memory: 16 << 30, free: 0, remaining: 0) == nil) // Already here.
}

@Test func progressIsInPlainWords() {
    #expect(ModelFit.progress(done: 2_100_000_000, total: 8_300_000_000, perSecond: 12_500_000) == "2.1 of 8.3 GB · about 9 minutes left")
    #expect(ModelFit.progress(done: 0, total: 8_300_000_000, perSecond: 0) == "0.0 of 8.3 GB")
}

@Test func nimblesOwnAIAnswersInTheAgreedShape() throws {
    let connection = AIConnection(provider: .nimble, base: URL(string: "http://127.0.0.1:5000/v1")!, model: "m")
    let request = try AIWire.request(connection, secret: "k", instructions: "i", turns: [.person("hi", picture: nil)])
    let body = try #require(JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: Any])
    #expect(request.url?.absoluteString == "http://127.0.0.1:5000/v1/chat/completions" && request.value(forHTTPHeaderField: "Authorization") == "Bearer k")
    #expect((body["chat_template_kwargs"] as? [String: Bool])?["enable_thinking"] == false && body["response_format"] != nil)
    #expect(!AIProvider.nimble.usesKey)
}

@Test func anAIThatIsAlreadyOnThisMacIsUsed() throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString), own = root.appending(path: "own"), other = root.appending(path: "other"), half = root.appending(path: "half")
    defer { try? FileManager.default.removeItem(at: root) }
    let files = [ModelFile(name: "a.gguf", size: 4, sha256: ""), ModelFile(name: "b.gguf", size: 2, sha256: "")]
    for folder in [own, other, half] { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    try Data("aaaa".utf8).write(to: half.appending(path: "a.gguf"))
    try Data("a".utf8).write(to: files[0].partial(in: own))
    #expect(!ModelFile.adopt(files, into: own, from: [half])) // Half a set is no set.
    #expect(files[0].have(in: own) == 1) // And the download goes on where it was.
    try Data("aaaa".utf8).write(to: other.appending(path: "a.gguf"))
    try Data("bb".utf8).write(to: other.appending(path: "b.gguf"))
    #expect(ModelFile.adopt(files, into: own, from: [half, other]))
    #expect(try Data(contentsOf: own.appending(path: "b.gguf")) == Data("bb".utf8))
    #expect(!FileManager.default.fileExists(atPath: files[0].partial(in: own).path))
    try FileManager.default.removeItem(at: other) // It stays when the other Nimble goes.
    #expect(ModelFile.adopt(files, into: own, from: []))
}
