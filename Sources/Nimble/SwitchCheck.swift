#if NIMBLE_TOOLS
import AppKit
import NimbleCore

/// Starts real tasks with Nimble's own AI, changes its mind halfway, and checks that the old task ends and only its own tab closes.
@MainActor
enum SwitchCheck {
    private struct Round { let first: String; let after: Double; let then: [String]; let ends: String }
    private static let rounds = [
        Round(first: "find me a hotel in Rome with a pool and free breakfast", after: 2.5, then: ["open YouTube"], ends: "www.youtube.com"),
        Round(first: "find me a hotel in Berlin with a sauna", after: 4, then: ["for two people", "actually, open Wikipedia"], ends: "en.wikipedia.org"),
        Round(first: "find me a hotel in Paris with a gym", after: 3, then: ["stop", "open YouTube"], ends: "www.youtube.com"),
        Round(first: "find me a hotel in Madrid with parking", after: 3, then: ["forget it"], ends: ""),
    ]

    static func run() async throws {
        let hub = AIHub(vault: Vault(service: "local.nimble.switchcheck")), clock = ContinuousClock()
        _ = try await hub.connectNimble()
        let controller = Controller(catalog: .scan(), hub: hub)
        func browser() -> NSRunningApplication? { NSWorkspace.shared.runningApplications.first(where: ScreenReader.isBrowser) }
        func tabs() -> Int { browser().map { ScreenReader.tabs(of: $0).count } ?? 0 }
        func host() -> String { browser().flatMap(ScreenReader.pageAddress)?.host() ?? "none" }
        _ = try await hub.local.ready()
        await hub.local.warmUp(instructions: Brain.localInstructions)
        let before = tabs(), home = host()
        print("tabs before:", before)
        for round in rounds {
            controller.handlePhrase(round.first)
            try await Task.sleep(for: .seconds(round.after))
            print("\n\(round.first)\n  working: \(controller.mode) | \(controller.status) | tabs \(tabs()) | \(host())")
            var said = clock.now
            for words in round.then {
                said = clock.now
                controller.handlePhrase(words)
                print("  “\(words)” -> \(controller.status)")
                if words != round.then.last { try await Task.sleep(for: .milliseconds(700)) }
            }
            let goal = round.ends.isEmpty ? home : round.ends, wanted = before + (round.ends.isEmpty ? 0 : 1)
            var last = ""
            while clock.now - said < .seconds(6), host() != goal || tabs() != wanted {
                let line = "tabs \(tabs()) | \(host()) | \(controller.status)"
                if line != last { print("    \(clock.now - said)  \(line)"); last = line }
                try await Task.sleep(for: .milliseconds(20))
            }
            print("  there after \(clock.now - said) | \(host()) | tabs \(tabs()), wanted \(wanted)")
            try await Task.sleep(for: .seconds(4)) // The old task must stay quiet.
            print("  4 s later: \(controller.mode) | \(controller.status) | \(host()) | tabs \(tabs()) |", host() == goal && tabs() == wanted ? "OK" : "WRONG")
            if !round.ends.isEmpty { controller.handlePhrase("close it"); try await Task.sleep(for: .seconds(1.2)) }
        }
        print("\ntabs after:", tabs(), "| same page in front:", host() == home)
        controller.stop()
        await hub.local.stop()
    }
}
#endif
