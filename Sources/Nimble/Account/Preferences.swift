import AppKit
import AVFoundation
import Carbon.HIToolbox
import Foundation
import NimbleCore
import Observation

/// A shortcut the person picked, such as Option + Space.
struct Shortcut: Codable, Equatable {
    let key: UInt32, modifiers: UInt32, name: String
    static let usual = Shortcut(key: UInt32(kVK_Space), modifiers: UInt32(optionKey), name: "Option + Space")
}

/// Choices saved on this Mac. Nothing private goes here.
@MainActor @Observable
final class Preferences {
    static let shared = Preferences()
    private let store = UserDefaults.standard

    var allowsPictures: Bool { didSet { store.set(allowsPictures, forKey: "pictures") } }
    var asksEveryTime: Bool { didSet { store.set(asksEveryTime, forKey: "asksEveryTime") } }
    /// On a MacBook with a notch the bar lives there. Without one it stays near the bottom.
    var usesNotch: Bool { didSet { store.set(usesNotch, forKey: "usesNotch"); onBarMoved() } }
    @ObservationIgnored var onBarMoved: () -> Void = {}
    var microphone: String { didSet { store.set(microphone, forKey: "microphone") } }
    var hasSeenPlanNote: Bool { didSet { store.set(hasSeenPlanNote, forKey: "seenPlanNote") } }
    var hasTried: Bool { didSet { store.set(hasTried, forKey: "hasTried") } }
    var hasFinishedSetup: Bool { didSet { store.set(hasFinishedSetup, forKey: "hasFinishedSetup") } }
    private(set) var hasGoal: Bool
    private(set) var goal: Goal
    private(set) var shortcut: Shortcut

    private init() {
        allowsPictures = store.object(forKey: "pictures") as? Bool ?? true
        asksEveryTime = store.bool(forKey: "asksEveryTime")
        usesNotch = store.object(forKey: "usesNotch") as? Bool ?? true
        microphone = store.string(forKey: "microphone") ?? ""
        hasSeenPlanNote = store.bool(forKey: "seenPlanNote")
        hasTried = store.bool(forKey: "hasTried")
        hasFinishedSetup = store.bool(forKey: "hasFinishedSetup")
        let saved = store.string(forKey: "goal").flatMap(Goal.init)
        hasGoal = saved != nil
        goal = saved ?? .everyday
        shortcut = store.data(forKey: "shortcut").flatMap { try? JSONDecoder().decode(Shortcut.self, from: $0) } ?? .usual
    }

    func choose(_ new: Goal) {
        goal = new
        hasGoal = true
        store.set(new.rawValue, forKey: "goal")
    }

    /// Keeps the old shortcut if another app already owns the new one.
    func use(_ new: Shortcut) -> Bool {
        guard HotKeys.setTalk(new) else { _ = HotKeys.setTalk(shortcut); return false }
        shortcut = new
        store.set(try? JSONEncoder().encode(new), forKey: "shortcut")
        return true
    }

    static var microphones: [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified).devices
    }
}

extension Shortcut {
    private static let names: [Int: String] = [kVK_Space: "Space", kVK_Return: "Return", kVK_Tab: "Tab", kVK_ANSI_KeypadEnter: "Enter"]

    /// Needs a modifier, so a plain letter is never taken over.
    init?(_ event: NSEvent) {
        let held: [(NSEvent.ModifierFlags, Int, String)] = [(.control, controlKey, "Control"), (.option, optionKey, "Option"),
                                                            (.shift, shiftKey, "Shift"), (.command, cmdKey, "Command")]
        let used = held.filter { event.modifierFlags.contains($0.0) }
        guard used.contains(where: { $0.2 != "Shift" }), Int(event.keyCode) != kVK_Escape else { return nil }
        let letter = Self.names[Int(event.keyCode)] ?? event.charactersIgnoringModifiers?.uppercased() ?? ""
        guard !letter.isEmpty else { return nil }
        self.init(key: UInt32(event.keyCode), modifiers: UInt32(used.reduce(0) { $0 | $1.1 }), name: (used.map(\.2) + [letter]).joined(separator: " + "))
    }
}
