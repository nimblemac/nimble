import Foundation

/// Fetches a big file, goes on where it stopped, and only keeps it once the fingerprint is right.
public struct Downloader: Sendable {
    public enum Problem: LocalizedError, Equatable {
        case offline, damaged, diskFull, refused(Int)
        public var errorDescription: String? {
            switch self {
            case .offline: "The internet went away. Press “Continue download” when it’s back. Nothing is lost."
            case .damaged: "The download got damaged on the way. Please try again."
            case .diskFull: "Your Mac is out of space. Free some up, then press “Continue download”."
            case .refused(let code): "The download isn’t available right now (\(code)). Please try again later."
            }
        }
    }

    private let setup: URLSessionConfiguration
    private let pauses: [Duration]
    private let pieceSize: Int
    /// The file's server limits every connection, so several together are many times faster.
    private static let lines = 8
    /// How far ahead of the disk the lines may run. This is what the download can hold in memory.
    private static let piecesAhead = 12

    /// One pause for every try in a row that brings nothing. Any progress starts the count again.
    public init(setup: URLSessionConfiguration = .ephemeral, pauses: [Duration] = [.seconds(1), .seconds(3), .seconds(10), .seconds(30), .seconds(60)],
                pieceSize: Int = 16 << 20) {
        self.setup = setup
        self.pauses = pauses
        self.pieceSize = pieceSize
    }

    public func fetch(_ file: ModelFile, from source: URL, to folder: URL, progress: @escaping @Sendable (Int64) -> Void,
                      checking: @escaping @Sendable () -> Void = {}) async throws {
        let place = folder.appending(path: file.name), part = file.partial(in: folder)
        if file.isWhole(at: place) { return progress(file.size) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        if ModelFile.length(of: part) > file.size { try FileManager.default.removeItem(at: part) }
        do { try await fetchTogether(file, from: source.appending(path: file.name), into: part, progress) } catch is Piece.NoParts {} // Then one line has to do.
        var failures = 0
        while ModelFile.length(of: part) < file.size {
            let before = ModelFile.length(of: part)
            do { try await attempt(source.appending(path: file.name), into: part, upTo: file.size, progress) } catch let error as URLError where error.code != .cancelled {
                try Task.checkCancellation()
                failures = ModelFile.length(of: part) > before ? 0 : failures + 1
                guard failures <= pauses.count else { throw Problem.offline }
                try await Task.sleep(for: pauses[max(failures - 1, 0)])
            }
            try Task.checkCancellation()
        }
        checking()
        guard try file.isGenuine(at: part) else {
            try FileManager.default.removeItem(at: part)
            throw Problem.damaged
        }
        try? FileManager.default.removeItem(at: place)
        try FileManager.default.moveItem(at: part, to: place)
    }

    // MARK: Several lines at once

    /// Everything reaches the disk in order, so the unfinished file is always whole up to where it ends, and any version of Nimble can go on with it.
    private func fetchTogether(_ file: ModelFile, from address: URL, into part: URL, _ progress: @escaping @Sendable (Int64) -> Void) async throws {
        let start = ModelFile.length(of: part), count = Int((file.size - start + Int64(pieceSize) - 1) / Int64(pieceSize))
        guard count > 0 else { return }
        if !FileManager.default.fileExists(atPath: part.path), !FileManager.default.createFile(atPath: part.path, contents: nil) { throw Problem.diskFull }
        let disk = try FileHandle(forWritingTo: part)
        try disk.seekToEnd()
        let counter = ByteCount(from: start, tell: progress)
        // Each line gets its own session, because one session would squeeze them all into one connection.
        let lines = (0..<min(Self.lines, count)).map { _ in URLSession(configuration: setup) }
        defer { lines.forEach { $0.invalidateAndCancel() }; try? disk.close() }
        var pieces: [Int: Piece] = [:], written = 0
        do {
            try await withThrowingTaskGroup(of: Int.self) { group in
                var free = Array(lines.indices), next = 0
                while written < count {
                    while next < min(count, written + Self.piecesAhead), let line = free.popLast() {
                        let from = start + Int64(next) * Int64(pieceSize)
                        let piece = Piece(start: from, size: Int(min(Int64(pieceSize), file.size - from)), arrived: counter.add)
                        pieces[next] = piece
                        next += 1
                        group.addTask { try await finish(piece, address, lines[line]); return line }
                    }
                    guard let line = try await group.next() else { break }
                    free.append(line)
                    while let piece = pieces[written], piece.isWhole {
                        try write(piece.data, to: disk)
                        pieces[written] = nil
                        written += 1
                    }
                }
            }
        } catch {
            // What came in without a gap is kept, so a bad connection still gets further every time.
            while let piece = pieces[written] {
                try? write(piece.data, to: disk)
                guard piece.isWhole else { break }
                written += 1
            }
            throw error
        }
    }

    /// Tries again where this piece stopped. Anything new starts the count again.
    private func finish(_ piece: Piece, _ address: URL, _ line: URLSession) async throws {
        var failures = 0
        while !piece.isWhole {
            let before = piece.data.count
            do { try await piece.load(address, over: line) } catch let error as URLError where error.code != .cancelled {
                try Task.checkCancellation()
                failures = piece.data.count > before ? 0 : failures + 1
                guard failures <= pauses.count else { throw Problem.offline }
                try await Task.sleep(for: pauses.isEmpty ? .zero : pauses[max(failures - 1, 0)])
            }
            try Task.checkCancellation()
        }
    }

    private func write(_ data: Data, to disk: FileHandle) throws {
        do { try disk.write(contentsOf: data) } catch where (error as NSError).code == NSFileWriteOutOfSpaceError { throw Problem.diskFull }
    }

    // MARK: One line

    private func attempt(_ url: URL, into part: URL, upTo size: Int64, _ progress: @escaping @Sendable (Int64) -> Void) async throws {
        let have = ModelFile.length(of: part)
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 60)
        if have > 0 { request.setValue("bytes=\(have)-", forHTTPHeaderField: "Range") }
        let writer = Writer(part: part, have: have, size: size, progress: progress)
        let session = URLSession(configuration: setup, delegate: writer, delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: request)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { writer.begin(task, $0) }
        } onCancel: { task.cancel() }
    }
}

/// Writes straight to disk, so gigabytes never pile up in memory. The session calls it one piece at a time.
private final class Writer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let part: URL, size: Int64, progress: @Sendable (Int64) -> Void
    private var have: Int64
    private var handle: FileHandle?
    /// The screen needs a few updates a second, not one for every piece.
    private static let step: Int64 = 4_000_000
    private var told: Int64 = 0
    private var problem: Error?
    private var waiting: CheckedContinuation<Void, Error>?

    init(part: URL, have: Int64, size: Int64, progress: @escaping @Sendable (Int64) -> Void) {
        (self.part, self.have, self.size, self.progress) = (part, have, size, progress)
    }

    func begin(_ task: URLSessionDataTask, _ continuation: CheckedContinuation<Void, Error>) {
        waiting = continuation
        task.resume()
    }

    /// Big files often live at another address of the same service. Never over an open connection.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest) async -> URLRequest? {
        request.url?.scheme == "https" ? request : nil
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse) async -> URLSession.ResponseDisposition {
        let reply = response as? HTTPURLResponse, status = reply?.statusCode ?? 0
        let goesOn = status == 206 && reply?.value(forHTTPHeaderField: "Content-Range")?.hasPrefix("bytes \(have)-") == true
        do {
            guard goesOn || status == 200 else { throw status == 429 || status >= 500 ? URLError(.badServerResponse) : Downloader.Problem.refused(status) }
            if !goesOn { have = 0 } // The server sends it from the start.
            if !FileManager.default.fileExists(atPath: part.path), !FileManager.default.createFile(atPath: part.path, contents: nil) { throw Downloader.Problem.diskFull }
            let file = try FileHandle(forWritingTo: part)
            try file.truncate(atOffset: UInt64(have))
            try file.seekToEnd()
            handle = file
            return .allow
        } catch { problem = error; return .cancel }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard problem == nil else { return }
        do {
            guard have + Int64(data.count) <= size else { throw Downloader.Problem.damaged }
            try handle?.write(contentsOf: data)
            have += Int64(data.count)
            if have - told >= Self.step || have == size { told = have; progress(have) }
        } catch {
            problem = (error as NSError).code == NSFileWriteOutOfSpaceError ? Downloader.Problem.diskFull : error
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle?.close()
        if let found = problem ?? error { waiting?.resume(throwing: found) }
        else if have < size { waiting?.resume(throwing: URLError(.networkConnectionLost)) } else { waiting?.resume() }
        waiting = nil
    }
}
