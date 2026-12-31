import AVFoundation
import NimbleCore
import Speech

/// Converts microphone audio, spots speech, and sends only speech to the recognizer.
/// Audio from just before speech starts is kept so first words are not clipped.
final class AudioFeed: @unchecked Sendable {
    private let lock = NSLock()
    private let target: AVAudioFormat
    private let onLevel: @Sendable (Double, SpeechGate.Event) -> Void
    private var output: AsyncStream<AnalyzerInput>.Continuation?
    private var held: [AVAudioPCMBuffer] = []
    /// Everything said since the last request, pauses included.
    private var sentence: [AVAudioPCMBuffer] = []
    private var sentenceFrames = 0.0
    private var isRecording = false
    private var received = 0
    private var converter: AVAudioConverter?
    private var gate = SpeechGate()
    private static let leadIn = 0.5
    private static let longestSentence = 60.0

    init(target: AVAudioFormat, onLevel: @escaping @Sendable (Double, SpeechGate.Event) -> Void) {
        self.target = target
        self.onLevel = onLevel
    }

    func send(to next: AsyncStream<AnalyzerInput>.Continuation?) { lock.withLock { output = next } }

    var buffersHeard: Int { lock.withLock { received } }

    func wholeSentence() -> [AVAudioPCMBuffer] { lock.withLock { sentence } }
    func startNewSentence() { lock.withLock { sentence = []; sentenceFrames = 0; isRecording = false } }

    /// Keeps every sound from the first word until the request runs, so quiet words are never lost.
    private func record(_ buffers: [AVAudioPCMBuffer]) {
        sentence += buffers
        sentenceFrames += buffers.reduce(0.0) { $0 + Double($1.frameLength) }
        while sentenceFrames > Self.longestSentence * target.sampleRate, !sentence.isEmpty {
            sentenceFrames -= Double(sentence.removeFirst().frameLength)
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        let (level, event) = lock.withLock { () -> (Double, SpeechGate.Event) in
            received += 1
            let level = Self.loudness(buffer)
            let step = gate.hearing(level: level, seconds: Double(buffer.frameLength) / buffer.format.sampleRate)
            gate = step.gate
            if let converted = convert(buffer) {
                held.append(converted)
                if isRecording { record([converted]) } else if gate.isSpeaking { isRecording = true; record(held) }
            }
            if gate.isSpeaking || step.event == .ended { flush() } else { trim() }
            if step.event == .ended { output = nil }
            return (level, step.event)
        }
        onLevel(level, event)
    }

    private func flush() {
        guard let output else { return } // The next recognizer is still getting ready, so hold on to it.
        held.forEach { output.yield(AnalyzerInput(buffer: $0)) }
        held = []
    }

    private func trim() {
        let limit = Int(Self.leadIn * target.sampleRate)
        while held.count > 1, held.dropFirst().reduce(0, { $0 + Int($1.frameLength) }) >= limit { held.removeFirst() }
    }

    private static func loudness(_ buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        let count = Int(buffer.frameLength)
        return ((0..<count).reduce(0.0) { $0 + Double(samples[$1] * samples[$1]) } / Double(count)).squareRoot()
    }

    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: target)
            converter?.primeMethod = .none
        }
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let converter, let result = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity) else { return nil }
        var isUsed = false, error: NSError?
        converter.convert(to: result, error: &error) { _, status in
            status.pointee = isUsed ? .noDataNow : .haveData
            defer { isUsed = true }
            return isUsed ? nil : buffer
        }
        return error == nil && result.frameLength > 0 ? result : nil
    }
}
