/// Notices when someone starts and stops talking, from loudness alone.
/// Adapts to background noise, so a fan does not count as speech.
public struct SpeechGate: Equatable, Sendable {
    public enum Event: Equatable, Sendable { case none, started, ended }

    private let noise: Double
    private let loudFor: Double
    private let quietFor: Double
    public let isSpeaking: Bool

    private static let quietest = 0.0015
    private static let overNoise = 2.6
    /// Once someone is talking, quieter words still count.
    private static let overNoiseWhileTalking = 1.6
    private static let startAfter = 0.04
    private static let endAfter = 0.28
    private static let noiseRise = 0.35

    public init() { self.init(noise: 0.003, loudFor: 0, quietFor: 0, isSpeaking: false) }

    private init(noise: Double, loudFor: Double, quietFor: Double, isSpeaking: Bool) {
        self.noise = noise
        self.loudFor = loudFor
        self.quietFor = quietFor
        self.isSpeaking = isSpeaking
    }

    public func hearing(level: Double, seconds: Double) -> (gate: SpeechGate, event: Event) {
        let needed = isSpeaking ? Self.overNoiseWhileTalking : Self.overNoise
        let isLoud = level > max(noise, Self.quietest) * needed
        // Fall to a quieter room at once, climb slowly so speech is not learned as noise.
        // While talking it only creeps, so soft words are not mistaken for the room.
        let isRising = level > noise
        let speed = isRising && (isLoud || isSpeaking) ? Self.noiseRise * 0.1 : Self.noiseRise * 10
        let rate = min(1, seconds * speed)
        let nextNoise = noise + (level - noise) * rate
        let loud = isLoud ? loudFor + seconds : 0
        let quiet = isLoud ? 0 : quietFor + seconds
        let starts = !isSpeaking && loud >= Self.startAfter
        let ends = isSpeaking && quiet >= Self.endAfter
        let gate = SpeechGate(noise: nextNoise, loudFor: loud, quietFor: quiet,
                              isSpeaking: starts || (isSpeaking && !ends))
        return (gate, starts ? .started : ends ? .ended : .none)
    }
}
