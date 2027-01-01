import AVFoundation
import NimbleCore

/// Lines up the microphone with what the Mac plays and passes on only what came from the room.
final class EchoFilter: @unchecked Sendable {
    /// The Mac's sound comes in tiny pieces that are lost if they have to wait, so it has its own lock.
    private let lock = NSLock(), playedLock = NSLock()
    private let format = AVAudioFormat(standardFormatWithSampleRate: EchoCanceller.sampleRate, channels: 1)!
    private let stereo = AVAudioFormat(standardFormatWithSampleRate: EchoCanceller.sampleRate, channels: 2)!
    private let toFeed: @Sendable (AVAudioPCMBuffer) -> Void
    private let onPlaying: @Sendable (Bool) -> Void
    private var isPlaying = false
    private var canceller = EchoCanceller()
    /// Left and right.
    private var played = [SoundTimeline](repeating: SoundTimeline(rate: EchoCanceller.sampleRate, seconds: 2), count: 2)
    private var heard: [Float] = []
    private var heardAt = 0.0
    private var hasPlayedSound = false
    private var heardConverter: AVAudioConverter?, playedConverter: AVAudioConverter?
    /// How long to wait for the Mac's sound before going on without it.
    private static let patience = 0.15
    /// The microphone's own times jump in steps of 11 ms, so samples are counted and only a real gap is believed.
    private static let gap = 0.03
    private var firstHeard = 0.0, secondsHeard = 0.0
    private var isLinedUp = false

    init(onPlaying: @escaping @Sendable (Bool) -> Void, toFeed: @escaping @Sendable (AVAudioPCMBuffer) -> Void) {
        self.onPlaying = onPlaying
        self.toFeed = toFeed
    }

    /// Other speakers sound different, so learn again.
    func startOver() {
        lock.withLock {
            canceller = EchoCanceller()
            playedLock.withLock { hasPlayedSound = false }
        }
    }

    func add(played buffer: AVAudioPCMBuffer, at time: Double) {
        playedLock.withLock {
            guard let sides = samples(buffer, &playedConverter, stereo), sides.count == played.count else { return }
            for side in sides.indices { played[side].add(sides[side], at: time) }
            hasPlayedSound = true
        }
    }

    func add(heard buffer: AVAudioPCMBuffer, at reported: Double) {
        let clean: AVAudioPCMBuffer? = lock.withLock {
            let hasGap = noteTime(buffer, reported)
            let played = playedLock.withLock { hasPlayedSound ? self.played : nil }
            guard let played, let sound = samples(buffer, &heardConverter, format)?.first else { isLinedUp = false; return buffer }
            if hasGap || !isLinedUp {
                heardAt = firstHeard + secondsHeard - Double(buffer.frameLength) / buffer.format.sampleRate
                heard = []
                isLinedUp = true
            }
            heard += sound
            let clean = cleanWhatIsReady(played)
            if canceller.isPlayingAloud != isPlaying { isPlaying.toggle(); onPlaying(isPlaying) }
            return clean
        }
        if let clean { toFeed(clean) }
    }

    /// True at the start and after a real gap.
    private func noteTime(_ buffer: AVAudioPCMBuffer, _ reported: Double) -> Bool {
        let hasGap = abs(firstHeard + secondsHeard - reported) > Self.gap
        if hasGap {
            firstHeard = reported
            secondsHeard = 0
        }
        secondsHeard += Double(buffer.frameLength) / buffer.format.sampleRate
        return hasGap
    }

    private func cleanWhatIsReady(_ played: [SoundTimeline]) -> AVAudioPCMBuffer? {
        let size = EchoCanceller.block, length = Double(size) / format.sampleRate
        let end = heardAt + Double(heard.count) / format.sampleRate
        let playedEnd = played[0].end, isLate = end - playedEnd > Self.patience
        var clean: [Float] = [], used = 0
        while heard.count - used >= size, isLate || heardAt + length <= playedEnd {
            clean += canceller.clean(heard: Array(heard[used..<(used + size)]), played: played.map { $0.sound(from: heardAt, count: size) })
            used += size
            heardAt += length
        }
        heard.removeFirst(used)
        return buffer(clean)
    }

    private func buffer(_ sound: [Float]) -> AVAudioPCMBuffer? {
        guard !sound.isEmpty, let result = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.count)) else { return nil }
        result.frameLength = AVAudioFrameCount(sound.count)
        sound.withUnsafeBufferPointer { result.floatChannelData![0].update(from: $0.baseAddress!, count: sound.count) }
        return result
    }

    private func samples(_ buffer: AVAudioPCMBuffer, _ converter: inout AVAudioConverter?, _ format: AVAudioFormat) -> [[Float]]? {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            converter?.primeMethod = .none
        }
        guard let converter, let result = converter.changed(buffer), let sound = result.floatChannelData else { return nil }
        return (0..<Int(format.channelCount)).map { Array(UnsafeBufferPointer(start: sound[$0], count: Int(result.frameLength))) }
    }
}

extension AVAudioConverter {
    /// The next piece of a continuing sound, in the new format.
    func changed(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let ratio = outputFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 16
        guard let result = AVAudioPCMBuffer(pcmFormat: outputFormat, frameCapacity: capacity) else { return nil }
        var isUsed = false, error: NSError?
        convert(to: result, error: &error) { _, status in
            status.pointee = isUsed ? .noDataNow : .haveData
            defer { isUsed = true }
            return isUsed ? nil : buffer
        }
        return error == nil && result.frameLength > 0 ? result : nil
    }
}
