import Testing
@testable import NimbleCore

private func events(_ levels: [(Double, Double)]) -> [SpeechGate.Event] {
    var gate = SpeechGate(), found: [SpeechGate.Event] = []
    for (level, seconds) in levels {
        for _ in 0..<Int(seconds / 0.02) {
            let step = gate.hearing(level: level, seconds: 0.02)
            gate = step.gate
            if step.event != .none { found.append(step.event) }
        }
    }
    return found
}

@Test func findsStartAndEndOfSpeech() { #expect(events([(0.001, 1), (0.08, 1), (0.001, 1)]) == [.started, .ended]) }
@Test func shortGapsBetweenWordsDoNotEndSpeech() {
    #expect(events([(0.08, 0.5), (0.001, 0.15), (0.08, 0.5), (0.001, 0.5)]) == [.started, .ended])
}
@Test func steadyNoiseIsNotSpeechAndSpeechOverItStillCounts() {
    #expect(events([(0.006, 3), (0.08, 1), (0.006, 1)]) == [.started, .ended])
}
@Test func softWordsMidSentenceStillCountAsTalking() {
    #expect(events([(0.004, 1), (0.03, 1), (0.009, 0.8), (0.03, 0.5), (0.004, 1)]) == [.started, .ended])
}
@Test func aRoomThatGetsLouderIsLearnedAsNoise() {
    #expect(events([(0.002, 1), (0.0045, 5), (0.08, 0.5), (0.0045, 1)]) == [.started, .ended])
}
