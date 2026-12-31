import AppKit

/// Two quiet sounds, so nobody has to look at the screen to know when to talk and when it's done.
@MainActor
enum Sounds {
    private static let volume: Float = 0.4
    private static let start = load("start"), done = load("done")

    static func playStart() { play(start) }
    static func playDone() { play(done) }

    private static func load(_ name: String) -> NSSound? {
        guard let file = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        let sound = NSSound(contentsOf: file, byReference: true)
        sound?.volume = volume
        return sound
    }
    private static func play(_ sound: NSSound?) {
        guard Preferences.shared.hasSounds, let sound else { return }
        sound.stop()
        sound.play()
    }
}
