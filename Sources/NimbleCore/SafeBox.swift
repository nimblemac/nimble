import CryptoKit
import Foundation
import Security

/// Small encrypted files that only this Mac can open. The key is made by the Mac's security chip and can't leave it.
///
/// Not the Keychain: that ties each item to one exact copy of the app, so every update would ask for the Mac password again.
public struct SafeBox: Sendable {
    public struct Failure: LocalizedError {
        public var errorDescription: String? { "Nimble couldn't save your sign-in on this Mac." }
    }

    private let folder: URL
    private let keys = KeyMemory()
    private static let privateFile = 0o600, privateFolder = 0o700

    public init(folder: URL) { self.folder = folder }

    /// Nothing when the item is missing, was changed, or came from another Mac. The person then signs in again.
    public func data(_ name: String) throws -> Data? {
        guard let sealed = try contents(of: file(name)) else { return nil }
        do {
            guard let key = try keys.key(loading: { try loadKey() }) else { return nil }
            return try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key, authenticating: Data(name.utf8))
        } catch {
            NSLog("Nimble: a saved item can't be opened: %@", String(describing: error))
            return nil
        }
    }

    public func save(_ data: Data, as name: String) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: Self.privateFolder])
        let key = try keys.key(loading: { try loadKey() ?? makeKey() }, orElse: { try makeKey() })
        guard let key, let sealed = try AES.GCM.seal(data, using: key, authenticating: Data(name.utf8)).combined else { throw Failure() }
        try write(sealed, to: file(name))
    }

    public func remove(_ name: String) throws {
        do { try FileManager.default.removeItem(at: file(name)) } catch CocoaError.fileNoSuchFile {}
    }

    private var keyFile: URL { folder.appending(path: "key") }
    private func file(_ name: String) -> URL { folder.appending(path: "\(name).sealed") }

    private func contents(of url: URL) throws -> Data? {
        do { return try Data(contentsOf: url) } catch CocoaError.fileReadNoSuchFile { return nil }
    }

    /// Written beside the old file first, so a crash never leaves half a file, and never readable by other people.
    private func write(_ data: Data, to url: URL) throws {
        let draft = folder.appending(path: UUID().uuidString)
        guard FileManager.default.createFile(atPath: draft.path, contents: data, attributes: [.posixPermissions: Self.privateFile]) else { throw Failure() }
        guard rename(draft.path, url.path) == 0 else {
            try? FileManager.default.removeItem(at: draft)
            throw Failure()
        }
    }

    private func loadKey() throws -> SymmetricKey? {
        guard let saved = try contents(of: keyFile) else { return nil }
        return try Self.unlock(SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: saved))
    }

    private func makeKey() throws -> SymmetricKey {
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, .privateKeyUsage, nil) else { throw Failure() }
        let chipKey = try SecureEnclave.P256.KeyAgreement.PrivateKey(accessControl: access)
        try write(chipKey.dataRepresentation, to: keyFile)
        return try Self.unlock(chipKey)
    }

    /// Only the chip that made the key can work this out, so the file on disk is useless anywhere else.
    private static func unlock(_ chipKey: SecureEnclave.P256.KeyAgreement.PrivateKey) throws -> SymmetricKey {
        try chipKey.sharedSecretFromKeyAgreement(with: chipKey.publicKey)
            .hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: Data("Nimble sign-ins".utf8), outputByteCount: 32)
    }
}

/// The chip takes a few milliseconds, so ask it once each time Nimble opens.
private final class KeyMemory: @unchecked Sendable {
    private let lock = NSLock()
    private var known: SymmetricKey?

    func key(loading load: () throws -> SymmetricKey?, orElse replace: (() throws -> SymmetricKey)? = nil) throws -> SymmetricKey? {
        try lock.withLock {
            if let known { return known }
            do { known = try load() } catch {
                guard let replace else { throw error }
                known = try replace()
            }
            return known
        }
    }
}
