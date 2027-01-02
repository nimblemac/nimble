import CryptoKit
import Foundation

/// One file of Nimble's AI. The fingerprint proves it is the right one, wherever it came from.
public struct ModelFile: Equatable, Sendable {
    public let name: String, size: Int64, sha256: String
    public init(name: String, size: Int64, sha256: String) { self.name = name; self.size = size; self.sha256 = sha256 }

    private static let chunk = 8 << 20

    public static func length(of place: URL) -> Int64 {
        ((try? FileManager.default.attributesOfItem(atPath: place.path))?[.size] as? NSNumber)?.int64Value ?? 0
    }
    public func isWhole(at place: URL) -> Bool { Self.length(of: place) == size }
    public func partial(in folder: URL) -> URL { folder.appending(path: name + ".part") }

    /// How much of it is already here, finished or not.
    public func have(in folder: URL) -> Int64 {
        isWhole(at: folder.appending(path: name)) ? size : min(Self.length(of: partial(in: folder)), size)
    }

    /// Looks for a finished set in the other folders, and shares it with this one. Both then use the same space on the disk.
    /// Files only get their final name after they have been checked, so a whole one with that name is a good one.
    public static func adopt(_ files: [ModelFile], into folder: URL, from others: [URL]) -> Bool {
        let isHere = { (file: ModelFile) in file.isWhole(at: folder.appending(path: file.name)) }
        if files.allSatisfy(isHere) { return true }
        guard let other = others.first(where: { place in files.allSatisfy { $0.isWhole(at: place.appending(path: $0.name)) } }) else { return false }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for file in files where !isHere(file) {
            let place = folder.appending(path: file.name)
            try? FileManager.default.removeItem(at: place)
            // Shares or fails, and never copies gigabytes.
            guard clonefile(other.appending(path: file.name).path, place.path, 0) == 0 else { return false }
            try? FileManager.default.removeItem(at: file.partial(in: folder))
        }
        return files.allSatisfy(isHere)
    }

    func isGenuine(at place: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: place)
        defer { try? handle.close() }
        var hash = SHA256()
        while let data = try autoreleasepool(invoking: { try handle.read(upToCount: Self.chunk) }), !data.isEmpty {
            try Task.checkCancellation()
            hash.update(data: data)
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined() == sha256
    }
}

/// Whether this Mac can run Nimble's AI, and the words that go with the download.
public enum ModelFit {
    private static let gigabyte = 1_000_000_000.0
    private static let memoryNeeded: UInt64 = 16 << 30
    /// macOS slows down when the disk is completely full.
    private static let spareSpace: Int64 = 5_000_000_000

    public enum Problem: Equatable, Sendable {
        case memory, space(Int64)
        public var text: String {
            switch self {
            case .memory: "Nimble’s AI needs a Mac with 16 GB of memory. On this Mac, connect ChatGPT instead."
            case .space(let missing): "Your Mac needs \(ModelFit.size(missing)) more free space. Empty the Trash or remove something big, then try again."
            }
        }
    }

    public static func problem(memory: UInt64, free: Int64, remaining: Int64) -> Problem? {
        if memory < memoryNeeded { return .memory }
        let missing = remaining + spareSpace - free
        return remaining > 0 && missing > 0 ? .space(missing) : nil
    }

    /// Always one decimal, so the numbers don't jump about.
    public static func size(_ bytes: Int64) -> String { String(format: "%.1f GB", Double(bytes) / gigabyte) }

    public static func progress(done: Int64, total: Int64, perSecond: Double) -> String {
        let amount = String(format: "%.1f of %.1f GB", Double(done) / gigabyte, Double(total) / gigabyte)
        guard perSecond > 0 else { return amount }
        let minutes = Int((Double(total - done) / perSecond / 60).rounded(.up))
        let left = minutes <= 1 ? "about a minute left" : minutes < 90 ? "about \(minutes) minutes left" : "about \(Int((Double(minutes) / 60).rounded())) hours left"
        return "\(amount) · \(left)"
    }
}
