import Testing
@testable import NimbleCore

private actor FakeMac {
    private(set) var claims = 0, downloads = 0, pauses = 0, checks = 0
    private let readyAtCheck: Int?, readyAfterDownloads: Int?, failingDownloads: Int
    struct Offline: Error {}

    init(readyAtCheck: Int? = nil, readyAfterDownloads: Int? = nil, failingDownloads: Int = 0) {
        self.readyAtCheck = readyAtCheck
        self.readyAfterDownloads = readyAfterDownloads
        self.failingDownloads = failingDownloads
    }
    func isReady() -> Bool {
        checks += 1
        if let readyAtCheck, checks >= readyAtCheck { return true }
        if let readyAfterDownloads, downloads - failingDownloads >= readyAfterDownloads { return true }
        return false
    }
    func claim() { claims += 1 }
    func download() throws { downloads += 1; if downloads <= failingDownloads { throw Offline() } }
    func pause() { pauses += 1 }

    nonisolated var setup: SpeechSetup {
        SpeechSetup(isReady: { await self.isReady() }, claim: { await self.claim() },
                    download: { try await self.download() }, pause: { _ in await self.pause() })
    }
}

@Test func readyFilesAreUsedAtOnce() async throws {
    let mac = FakeMac(readyAtCheck: 1)
    #expect(try await mac.setup.run())
    #expect(await mac.claims == 0)
    #expect(await mac.downloads == 0)
}

@Test func aMomentaryNoIsCheckedAgain() async throws {
    let mac = FakeMac(readyAtCheck: 4)
    #expect(try await mac.setup.run())
    #expect(await mac.pauses == 1)
}

@Test func missingFilesAreDownloaded() async throws {
    let mac = FakeMac(readyAfterDownloads: 1)
    #expect(try await mac.setup.run())
    #expect(await mac.downloads == 1)
    #expect(await mac.pauses == 0)
}

@Test func aFailedDownloadIsTriedAgain() async throws {
    let mac = FakeMac(readyAfterDownloads: 1, failingDownloads: 2)
    #expect(try await mac.setup.run())
    #expect(await mac.downloads == 3)
}

@Test func beingOfflineReportsTheRealProblem() async {
    let mac = FakeMac(failingDownloads: 99)
    await #expect(throws: FakeMac.Offline.self) { _ = try await mac.setup.run() }
    #expect(await mac.downloads == SpeechSetup.maxTries)
}

@Test func filesThatNeverArriveEndInANo() async throws {
    #expect(try await FakeMac().setup.run() == false)
}
