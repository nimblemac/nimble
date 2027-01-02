import Foundation
import NimbleCore

/// Where Nimble's AI lives on this Mac, and where it comes from.
enum ModelStore {
    static let name = "Holo 3.1"

    static let parts = [
        ModelFile(name: "Holo-3.1-9B.Q4_K_M.gguf", size: 5_629_110_176, sha256: "e667aadce4ffd17cd351c5228bc5dd10bd4f362875c9bd4163ff2dee58249ff0"),
        ModelFile(name: "Holo-3.1-9B.mmproj-Q8_0.gguf", size: 624_230_368, sha256: "f73c004cb5936351867593855eda826ece87f0bcc81539ee7f9a5e2beacaf5ad"),
    ]

    /// Nimble's own address once the files are there. Until then a public page, always this exact version.
    static let source: URL = {
        let set = (Bundle.main.object(forInfoDictionaryKey: "NimbleAIFiles") as? String).flatMap { $0.isEmpty ? nil : URL(string: $0) }
        return set ?? URL(string: "https://huggingface.co/mradermacher/Holo-3.1-9B-GGUF/resolve/ce69b76eaf72ddb71d270ee708d1c094b3dac346")!
    }()

    static let folder: URL = {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: Bundle.main.bundleIdentifier ?? "local.nimble.tools").appending(path: "AI")
    }()

    /// Another Nimble on this Mac, such as a test version, may already have it.
    private static var otherFolders: [URL] {
        let own = folder.deletingLastPathComponent(), support = own.deletingLastPathComponent()
        let apps = (try? FileManager.default.contentsOfDirectory(at: support, includingPropertiesForKeys: nil)) ?? []
        return apps.filter { app in app.lastPathComponent != own.lastPathComponent && ["com.nimblemac.", "local.nimble."].contains { app.lastPathComponent.hasPrefix($0) } }
            .map { $0.appending(path: "AI") }
    }

    /// True when the AI is on this Mac, also when another Nimble downloaded it.
    static func find() -> Bool { ModelFile.adopt(parts, into: folder, from: otherFolders) }

    /// Files only get their final name after they have been checked.
    static var isReady: Bool { files != nil }

    static var files: (model: URL, vision: URL)? {
        #if NIMBLE_TOOLS
        let given = ProcessInfo.processInfo.environment
        if let model = given["NIMBLE_MODEL"], let vision = given["NIMBLE_VISION"] { return (URL(fileURLWithPath: model), URL(fileURLWithPath: vision)) }
        #endif
        let all = parts.map { (file: $0, place: folder.appending(path: $0.name)) }
        guard all.allSatisfy({ $0.file.isWhole(at: $0.place) }) else { return nil }
        return (all[0].place, all[1].place)
    }
}
