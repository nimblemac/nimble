import Foundation
import NimbleCore
import Observation

/// Downloads Nimble's AI in the background and says how far it is.
@MainActor @Observable
final class LocalModel {
    enum State: Equatable { case missing, downloading, paused, checking, ready }

    private(set) var state = State.missing
    private(set) var done: Int64 = 0
    private(set) var problem = ""
    private(set) var perSecond = 0.0
    /// For telling them once that it is ready.
    var hasJustArrived = false
    @ObservationIgnored var onReady: () -> Void = {}
    @ObservationIgnored private var job: Task<Void, Never>?
    @ObservationIgnored private var mark: (time: ContinuousClock.Instant, done: Int64)?
    private static let speedEvery: Duration = .seconds(2)
    private static let wantedKey = "wantsLocalAI"
    private static let removedKey = "hasRemovedLocalAI" // What they threw away doesn't come back by itself.

    let total = ModelStore.parts.reduce(0) { $0 + $1.size }
    var share: Double { total > 0 ? Double(done) / Double(total) : 0 }
    var percent: Int { Int(share * 100) }
    var isBusy: Bool { state == .downloading || state == .checking }
    /// They asked for it, so setup can go on while it arrives.
    var isOnItsWay: Bool { state == .ready || isBusy || state == .paused }
    var amount: String { state == .checking ? "Checking that everything arrived" : ModelFit.progress(done: done, total: total, perSecond: state == .downloading ? perSecond : 0) }

    init() {
        let isHere = UserDefaults.standard.bool(forKey: Self.removedKey) ? ModelStore.isReady : ModelStore.find()
        done = have
        state = isHere ? .ready : done > 0 || UserDefaults.standard.bool(forKey: Self.wantedKey) ? .paused : .missing
    }

    private var have: Int64 { ModelStore.parts.reduce(0) { $0 + $1.have(in: ModelStore.folder) } }

    /// Nil when this Mac can run it.
    var misfit: ModelFit.Problem? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let free = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage ?? .max
        return ModelFit.problem(memory: ProcessInfo.processInfo.physicalMemory, free: free, remaining: total - have)
    }

    /// Goes on by itself after Nimble was closed halfway, unless they paused it.
    func resumeIfWanted() { if state == .paused, UserDefaults.standard.bool(forKey: Self.wantedKey) { start() } }

    /// Before asking anyone to download it: is it already on this Mac?
    func look() {
        guard !isBusy, state != .ready, !UserDefaults.standard.bool(forKey: Self.removedKey), ModelStore.find() else { return }
        arrive()
    }

    func start() {
        UserDefaults.standard.set(false, forKey: Self.removedKey)
        look()
        guard !isBusy, state != .ready else { return }
        problem = misfit?.text ?? ""
        guard problem.isEmpty else { return }
        UserDefaults.standard.set(true, forKey: Self.wantedKey)
        state = .downloading
        mark = nil
        perSecond = 0
        job = Task {
            // The Mac stays awake until it is done. The screen may still turn off.
            let awake = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Downloading Nimble’s AI")
            defer { ProcessInfo.processInfo.endActivity(awake) }
            do { try await fetchAll() } catch is CancellationError { rest() } catch let error as URLError where error.code == .cancelled { rest() } catch {
                rest()
                problem = (error as? LocalizedError)?.errorDescription ?? "The download stopped. Please try again."
            }
        }
    }

    func pause() {
        UserDefaults.standard.set(false, forKey: Self.wantedKey)
        job?.cancel()
    }

    /// Frees the space again.
    func remove() throws {
        pause()
        if FileManager.default.fileExists(atPath: ModelStore.folder.path) { try FileManager.default.removeItem(at: ModelStore.folder) }
        UserDefaults.standard.set(true, forKey: Self.removedKey)
        (state, done, problem) = (.missing, 0, "")
    }

    private func rest() { state = .paused; done = have }

    private func fetchAll() async throws {
        var before: Int64 = 0
        for file in ModelStore.parts {
            let base = before
            try await Downloader().fetch(file, from: ModelStore.source, to: ModelStore.folder,
                                         progress: { [weak self] count in Task { @MainActor in self?.moved(to: base + count) } },
                                         checking: { [weak self] in Task { @MainActor in self?.state = .checking } })
            state = .downloading
            before += file.size
        }
        try Task.checkCancellation()
        arrive()
    }

    private func arrive() {
        // Files that can be downloaded again don't belong in a backup.
        var folder = ModelStore.folder, rules = URLResourceValues()
        rules.isExcludedFromBackup = true
        try? folder.setResourceValues(rules)
        UserDefaults.standard.set(false, forKey: Self.wantedKey)
        (state, done, problem, hasJustArrived) = (.ready, total, "", true)
        onReady()
    }

    private func moved(to count: Int64) {
        guard state == .downloading, count >= done else { return }
        done = count
        let now = ContinuousClock.now
        guard let mark else { return mark = (now, count) }
        guard now - mark.time >= Self.speedEvery else { return }
        let fresh = Double(count - mark.done) / ((now - mark.time) / .seconds(1))
        perSecond = perSecond == 0 ? fresh : perSecond * 0.7 + fresh * 0.3 // Smoothed, so the time left doesn't jump.
        self.mark = (now, count)
    }

    #if NIMBLE_TOOLS
    func pretend(_ state: State, share: Double, perSecond: Double = 0, problem: String = "") {
        (self.state, done, self.perSecond, self.problem) = (state, Int64(Double(total) * share), perSecond, problem)
    }
    #endif
}
