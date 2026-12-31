import Foundation
import NimbleCore

/// A simple count for this month, kept on this Mac. The same numbers wait here until they reach the person's account.
enum Usage {
    private static let place = "usage"
    struct Month: Codable, Equatable { var name = "", requests = 0, tokens = 0 }

    static var thisMonth: Month {
        let name = Date.now.formatted(.iso8601.year().month())
        let saved = UserDefaults.standard.data(forKey: place).flatMap { try? JSONDecoder().decode(Month.self, from: $0) }
        return saved?.name == name ? saved ?? Month(name: name) : Month(name: name)
    }

    static func add(tokens: Int) {
        let now = thisMonth
        let next = Month(name: now.name, requests: now.requests + 1, tokens: now.tokens + tokens)
        if let data = try? JSONEncoder().encode(next) { UserDefaults.standard.set(data, forKey: place) }
        change { $0?.adding(tokens: tokens) }
    }

    /// One thing the person asked for is finished.
    static func addDone() { change { $0?.addingDone() } }

    // MARK: Waiting for the account

    private static let queuePlace = "usageQueue"
    private static let lock = NSLock()

    /// Nothing is queued until someone is signed in.
    static func start(for person: String) { change { $0?.owned(by: person) ?? UsageQueue(person: person) } }
    static func dropQueue() { change { _ in nil } }

    static func isDue(for person: String, isLaunch: Bool) -> Bool {
        lock.withLock { saved?.next(for: person, at: .now, isLaunch: isLaunch) != nil }
    }

    static func take(for person: String, isLaunch: Bool) -> UsageCount? {
        lock.withLock {
            let now = Date.now
            guard let queue = saved, let count = queue.next(for: person, at: now, isLaunch: isLaunch) else { return nil }
            save(queue.taking(count, at: now))
            return count
        }
    }

    /// Does nothing if they signed out meanwhile.
    static func putBack(_ count: UsageCount, for person: String) {
        change { $0?.person == person ? $0?.puttingBack(count) : $0 }
    }

    private static func change(_ next: (UsageQueue?) -> UsageQueue?) { lock.withLock { save(next(saved)) } }

    private static var saved: UsageQueue? {
        UserDefaults.standard.data(forKey: queuePlace).flatMap { try? JSONDecoder().decode(UsageQueue.self, from: $0) }
    }

    private static func save(_ queue: UsageQueue?) {
        guard let queue else { return UserDefaults.standard.removeObject(forKey: queuePlace) }
        if let data = try? JSONEncoder().encode(queue) { UserDefaults.standard.set(data, forKey: queuePlace) }
    }
}
