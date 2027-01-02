import Foundation

/// One part of a big file, kept in memory until the parts before it are on disk. It keeps what arrived when the line drops.
final class Piece: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    /// The server sends the whole file instead of a part.
    struct NoParts: Error {}

    private let start: Int64, size: Int
    private let arrived: @Sendable (Int) -> Void
    private let lock = NSLock()
    private var held = Data()
    private var problem: Error?
    private var waiting: CheckedContinuation<Void, Error>?

    init(start: Int64, size: Int, arrived: @escaping @Sendable (Int) -> Void) {
        (self.start, self.size, self.arrived) = (start, size, arrived)
        super.init()
        held.reserveCapacity(size)
    }

    var data: Data { lock.withLock { held } }
    var isWhole: Bool { lock.withLock { held.count == size } }

    /// Gets what is still missing.
    func load(_ address: URL, over line: URLSession) async throws {
        let have = Int64(data.count)
        var request = URLRequest(url: address, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        request.setValue("bytes=\(start + have)-\(start + Int64(size) - 1)", forHTTPHeaderField: "Range")
        let task = line.dataTask(with: request)
        task.delegate = self
        problem = nil
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { waiting = $0; task.resume() }
        } onCancel: { task.cancel() }
    }

    /// Big files often live at another address of the same service. Never over an open connection.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        request.url?.scheme == "https" ? request : nil
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        let reply = response as? HTTPURLResponse, status = reply?.statusCode ?? 0, from = start + Int64(data.count)
        if status == 206, reply?.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes \(from)-") == true { return .allow }
        switch status {
        case 200: problem = NoParts()
        case 206, 429, 500...: problem = URLError(.badServerResponse)
        default: problem = Downloader.Problem.refused(status)
        }
        return .cancel
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let fits = lock.withLock {
            guard held.count + data.count <= size else { return false }
            held.append(data)
            return true
        }
        guard fits else { problem = Downloader.Problem.damaged; return dataTask.cancel() }
        arrived(data.count)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let result = problem ?? error ?? (isWhole ? nil : URLError(.networkConnectionLost))
        if let result { waiting?.resume(throwing: result) } else { waiting?.resume() }
        waiting = nil
    }
}

/// Adds up what the lines bring, so the progress moves evenly.
final class ByteCount: @unchecked Sendable {
    /// The screen needs a few updates a second, not one for every packet.
    private static let step: Int64 = 4_000_000
    private let lock = NSLock()
    private var total: Int64, told: Int64
    private let tell: @Sendable (Int64) -> Void

    init(from start: Int64, tell: @escaping @Sendable (Int64) -> Void) { (total, told, self.tell) = (start, start, tell) }

    func add(_ count: Int) {
        let now: Int64? = lock.withLock {
            total += Int64(count)
            guard total - told >= Self.step else { return nil }
            told = total
            return total
        }
        if let now { tell(now) }
    }
}
