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
    /// Used when another app already owns the usual one.
    static let spare = Shortcut(key: UInt32(kVK_Space), modifiers: UInt32(controlKey | optionKey), name: "Control + Option + Space")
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
    var hasStarted: Bool { didSet { store.set(hasStarted, forKey: "hasStarted") } }
    var hasTried: Bool { didSet { store.set(hasTried, forKey: "hasTried") } }
    var hasFinishedSetup: Bool { didSet { store.set(hasFinishedSetup, forKey: "hasFinishedSetup") } }
    /// Free commands used before there is a plan.
    var free: FreeCommands { didSet { store.set(free.used, forKey: "freeUsed") } }
    var isLargeText: Bool { didSet { store.set(isLargeText, forKey: "largeText"); hasTextSize = true } }
    /// Takes music and videos on this Mac out of what Nimble hears.
    var ignoresOwnSound: Bool { didSet { store.set(ignoresOwnSound, forKey: "ignoresOwnSound") } }
    var hasSounds: Bool { didSet { store.set(hasSounds, forKey: "sounds") } }
    /// Whether they have answered if Nimble should open with the Mac.
    var hasStartUp: Bool { didSet { store.set(hasStartUp, forKey: "hasStartUp") } }
    /// Whether they picked an AI, or said "not now".
    var hasAnsweredAI: Bool { didSet { store.set(hasAnsweredAI, forKey: "hasAnsweredAI") } }
    /// Whether they have been told to say the name while music plays.
    var hasSeenSoundTip: Bool { didSet { store.set(hasSeenSoundTip, forKey: "hasSeenSoundTip") } }
    var hasWon: Bool { didSet { store.set(hasWon, forKey: "hasWon") } }
    var commandsDone: Int { didSet { store.set(commandsDone, forKey: "commandsDone") } }
    var hasAskedReview: Bool { didSet { store.set(hasAskedReview, forKey: "hasAskedReview") } }
    private(set) var hasTextSize: Bool
    private(set) var hasWork: Bool
    private(set) var work: Work?
    private(set) var hasSource: Bool
    private(set) var heardFrom: HeardFrom?
    private(set) var hasGoal: Bool
    private(set) var goal: Goal
    private(set) var shortcut: Shortcut

    private init() {
        allowsPictures = store.object(forKey: "pictures") as? Bool ?? true
        asksEveryTime = store.bool(forKey: "asksEveryTime")
        usesNotch = store.object(forKey: "usesNotch") as? Bool ?? true
        microphone = store.string(forKey: "microphone") ?? ""
        hasSeenPlanNote = store.bool(forKey: "seenPlanNote")
        hasStarted = store.bool(forKey: "hasStarted")
        hasTried = store.bool(forKey: "hasTried")
        hasFinishedSetup = store.bool(forKey: "hasFinishedSetup")
        free = FreeCommands(used: store.integer(forKey: "freeUsed"))
        isLargeText = store.bool(forKey: "largeText")
        ignoresOwnSound = store.object(forKey: "ignoresOwnSound") as? Bool ?? true
        hasSounds = store.object(forKey: "sounds") as? Bool ?? true
        hasStartUp = store.bool(forKey: "hasStartUp")
        hasAnsweredAI = store.bool(forKey: "hasAnsweredAI")
        hasSeenSoundTip = store.bool(forKey: "hasSeenSoundTip")
        hasWon = store.bool(forKey: "hasWon")
        commandsDone = store.integer(forKey: "commandsDone")
        hasAskedReview = store.bool(forKey: "hasAskedReview")
        work = store.string(forKey: "work").flatMap(Work.init)
        hasWork = store.object(forKey: "work") != nil
        hasTextSize = store.object(forKey: "largeText") != nil
        heardFrom = store.string(forKey: "heardFrom").flatMap(HeardFrom.init)
        hasSource = store.object(forKey: "heardFrom") != nil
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

    /// Nil when they would rather not say.
    func heard(from place: HeardFrom?) {
        heardFrom = place
        hasSource = true
        store.set(place?.rawValue ?? "", forKey: "heardFrom")
    }

    func does(_ new: Work?) {
        work = new
        hasWork = true
        store.set(new?.rawValue ?? "", forKey: "work")
    }

    var answers: SetupAnswers { SetupAnswers(goal: hasGoal ? goal : nil, heardFrom: heardFrom, work: work, hasLargeText: hasTextSize ? isLargeText : nil) }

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
