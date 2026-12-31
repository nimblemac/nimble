import Foundation
import Testing
@testable import NimbleCore

private func newFolder() -> URL { FileManager.default.temporaryDirectory.appending(path: "nimble-safebox-\(UUID().uuidString)") }
private let secret = Data("a pretend sign-in token".utf8)

@Test func aSavedItemOpensAgainAfterRestarting() throws {
    let folder = newFolder(); defer { try? FileManager.default.removeItem(at: folder) }
    try SafeBox(folder: folder).save(secret, as: "session")
    #expect(try SafeBox(folder: folder).data("session") == secret)
}

@Test func nothingReadableOrSharedIsLeftOnDisk() throws {
    let folder = newFolder(); defer { try? FileManager.default.removeItem(at: folder) }
    try SafeBox(folder: folder).save(secret, as: "session")
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    #expect(files.count == 2)
    for file in files {
        #expect(try Data(contentsOf: file).range(of: secret) == nil)
        #expect(try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int == 0o600)
    }
    #expect(try FileManager.default.attributesOfItem(atPath: folder.path)[.posixPermissions] as? Int == 0o700)
}

@Test func changedOrSwappedItemsAreRefused() throws {
    let folder = newFolder(); defer { try? FileManager.default.removeItem(at: folder) }
    let box = SafeBox(folder: folder), session = folder.appending(path: "session.sealed")
    try box.save(secret, as: "session")
    try FileManager.default.copyItem(at: session, to: folder.appending(path: "aiKey.sealed"))
    #expect(try box.data("aiKey") == nil)
    var bytes = try Data(contentsOf: session)
    bytes[bytes.count - 1] ^= 1
    try bytes.write(to: session)
    #expect(try box.data("session") == nil)
}

@Test func aLostKeyMeansSigningInAgainNotGettingStuck() throws {
    let folder = newFolder(); defer { try? FileManager.default.removeItem(at: folder) }
    try SafeBox(folder: folder).save(secret, as: "session")
    try Data("from another Mac".utf8).write(to: folder.appending(path: "key"))
    let box = SafeBox(folder: folder)
    #expect(try box.data("session") == nil)
    try box.save(secret, as: "session")
    #expect(try SafeBox(folder: folder).data("session") == secret)
}

@Test func removingIsFinalAndSafeToRepeat() throws {
    let folder = newFolder(); defer { try? FileManager.default.removeItem(at: folder) }
    let box = SafeBox(folder: folder)
    try box.remove("session")
    try box.save(secret, as: "session")
    try box.remove("session")
    try box.remove("session")
    #expect(try box.data("session") == nil)
}
