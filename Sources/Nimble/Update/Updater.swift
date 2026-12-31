import AppKit
import NimbleCore
import Security

/// Swaps this copy of Nimble for a newer one from the website. The old copy stays until the new one has passed every check.
enum Updater {
    enum Problem: LocalizedError {
        case download, notReal, cantReplace
        var errorDescription: String? {
            switch self {
            case .download: "The update didn't download. Check your internet and try again."
            case .notReal: "I couldn't confirm that update is really from Nimble, so I didn't install it."
            case .cantReplace: "I can't update Nimble where it is now. Move it to Applications, or download it from the website."
            }
        }
    }

    private static let longestDownload: TimeInterval = 300

    static func install(from page: URL, newerThan current: String) async throws {
        let app = Bundle.main.bundleURL
        guard canReplace(app) else { throw Problem.cantReplace }
        let work = FileManager.default.temporaryDirectory.appending(path: "Nimble-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: work) }
        let image = work.appending(path: "Nimble.dmg")
        try await download(page.appending(path: "Nimble.dmg"), to: image)
        try await replace(app, from: image, newerThan: current)
    }

    /// Opened straight from the download, macOS runs a hidden read-only copy, which can't be swapped.
    private static func canReplace(_ app: URL) -> Bool {
        !app.path.contains("/AppTranslocation/") && FileManager.default.isWritableFile(atPath: app.path)
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    private static func download(_ url: URL, to place: URL) async throws {
        do {
            let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: longestDownload)
            let (file, response) = try await Web.session.download(for: request)
            defer { try? FileManager.default.removeItem(at: file) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Problem.download }
            try FileManager.default.moveItem(at: file, to: place)
        } catch let error as URLError where error.code == .cancelled { throw CancellationError() } catch {
            NSLog("Nimble: the update didn't download: %@", String(describing: error))
            throw Problem.download
        }
    }

    static func replace(_ app: URL, from image: URL, newerThan current: String) async throws {
        let mount = image.deletingLastPathComponent().appending(path: "disk")
        guard await run("/usr/bin/hdiutil", ["attach", image.path, "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path]) == 0 else { throw Problem.download }
        let staging: URL
        do {
            staging = try FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        } catch { await eject(mount); throw Problem.cantReplace }
        defer { try? FileManager.default.removeItem(at: staging) }
        let fresh = staging.appending(path: "Nimble.app")
        do { try FileManager.default.copyItem(at: mount.appending(path: "Nimble.app"), to: fresh) } catch { await eject(mount); throw Problem.download }
        await eject(mount)
        // Checks the copy that will be used, not the one on the disk image, so nothing can change in between.
        guard isReal(fresh), let version = version(of: fresh), Release.isNewer(version, than: current) else { throw Problem.notReal }
        do { _ = try FileManager.default.replaceItemAt(app, withItemAt: fresh) } catch {
            NSLog("Nimble: the update couldn't be put in place: %@", String(describing: error))
            throw Problem.cantReplace
        }
    }

    private static func eject(_ mount: URL) async { _ = await run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) }

    /// Only an unchanged app signed with the same certificate as this one counts. macOS uses the same rule to keep its permissions.
    static func isReal(_ app: URL) -> Bool {
        var me: SecCode?, mine: SecStaticCode?, rule: SecRequirement?, other: SecStaticCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
              SecCodeCopyStaticCode(me, [], &mine) == errSecSuccess, let mine,
              SecCodeCopyDesignatedRequirement(mine, [], &rule) == errSecSuccess, let rule,
              SecStaticCodeCreateWithPath(app as CFURL, [], &other) == errSecSuccess, let other else { return false }
        let checks = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        return SecStaticCodeCheckValidity(other, checks, rule) == errSecSuccess
    }

    private static func version(of app: URL) -> String? {
        guard let data = try? Data(contentsOf: app.appending(path: "Contents/Info.plist")),
              let facts = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return nil }
        return facts["CFBundleShortVersionString"] as? String
    }

    private static func run(_ path: String, _ arguments: [String]) async -> Int32? {
        let tool = Process()
        tool.executableURL = URL(filePath: path)
        tool.arguments = arguments
        tool.standardOutput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        return await withCheckedContinuation { done in
            tool.terminationHandler = { done.resume(returning: $0.terminationStatus) }
            do { try tool.run() } catch {
                tool.terminationHandler = nil
                done.resume(returning: nil)
            }
        }
    }
}
