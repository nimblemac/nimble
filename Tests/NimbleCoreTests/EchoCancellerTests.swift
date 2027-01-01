import Foundation
import Testing
@testable import NimbleCore

private let block = EchoCanceller.block
private func loudness(_ sound: ArraySlice<Float>) -> Double { (sound.reduce(0.0) { $0 + Double($1 * $1) } / Double(sound.count)).squareRoot() }

/// Made-up sound that never repeats, like music or talk does not.
private func noise(_ count: Int, seed: UInt64, loud: Float) -> [Float] {
    var state = seed
    return (0..<count).map { _ in
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return (Float(state >> 40) / Float(1 << 24) * 2 - 1) * loud
    }
}

/// Comes and goes like syllables do. A steady tone is nothing like a voice.
private func speech(_ count: Int, from start: Int = 0) -> [Float] {
    let sound = noise(count, seed: 11, loud: 0.15)
    return sound.indices.map { $0 < start ? 0 : sound[$0] * max(0, sin(Float($0) * 0.002)) }
}

/// What a microphone hears when speakers play: later, quieter, and once more off a wall.
private func room(_ played: [Float]) -> [Float] {
    played.indices.map { (($0 >= 200 ? played[$0 - 200] : 0) * 0.3) + (($0 >= 900 ? played[$0 - 900] : 0) * 0.1) }
}

private func cut(_ channels: [[Float]], _ first: Int) -> [[Float]] { channels.map { Array($0[first..<(first + block)]) } }

private func clean(_ heard: [Float], _ played: [Float]...) -> [Float] {
    let canceller = EchoCanceller(channels: played.count)
    return stride(from: 0, to: heard.count - block + 1, by: block).flatMap {
        canceller.clean(heard: Array(heard[$0..<($0 + block)]), played: cut(played, $0))
    }
}

@Test func takesOutWhatTheMacPlays() {
    let played = noise(64_000, seed: 3, loud: 0.3), heard = room(played)
    let left = clean(heard, played)
    #expect(loudness(left[32_000...]) < loudness(heard[32_000...]) * 0.05)
}

/// Music is different in each speaker, and each speaker sounds different to the microphone.
@Test func takesOutStereo() {
    let left = noise(64_000, seed: 3, loud: 0.3), right = noise(64_000, seed: 8, loud: 0.3)
    let heard = zip(room(left), [0, 0, 0] + room(right).dropLast(3)).map { $0 - 0.7 * $1 }
    #expect(loudness(clean(heard, left, right)[32_000...]) < loudness(heard[32_000...]) * 0.08)
}

@Test func keepsAVoiceOverTheMacsSound() {
    let played = noise(64_000, seed: 3, loud: 0.3)
    let voice = speech(64_000, from: 40_000)
    let left = clean(zip(room(played), voice).map(+), played)
    let ratio = loudness(left[48_000..<60_000]) / loudness(voice[48_000..<60_000])
    #expect(ratio > 0.7 && ratio < 1.3)
}

@Test func changesNothingWhenTheMacIsQuiet() {
    let voice = (0..<16_000).map { 0.1 * sin(Float($0) * 0.2) }
    let left = clean(voice, [Float](repeating: 0, count: 16_000))
    // One block late, otherwise the same.
    for index in 1_000..<15_000 { #expect(abs(left[index + block] - voice[index]) < 0.001) }
}

@Test func headphonesDoNotSpoilAVoice() {
    let played = noise(64_000, seed: 5, loud: 0.3), voice = speech(64_000)
    let left = clean(voice, played)
    #expect(loudness(left[32_000...]) > loudness(voice[32_000...]) * 0.8)
}

@Test func soundIsFoundByWhenItHappened() {
    var line = SoundTimeline(rate: 1_000, seconds: 1)
    line.add([1, 2, 3, 4], at: 10)
    line.add([5, 6], at: 10.004)
    #expect(line.sound(from: 10.002, count: 3) == [3, 4, 5])
    #expect(line.sound(from: 9.999, count: 2) == [0, 1])
    #expect(line.sound(from: 10.005, count: 3) == [6, 0, 0])
}

@Test func aGapInTheSoundBecomesSilenceAndOldSoundIsForgotten() {
    var line = SoundTimeline(rate: 1_000, seconds: 0.1)
    line.add([1, 1], at: 5)
    line.add([2, 2], at: 5.012)
    #expect(line.sound(from: 5.006, count: 1) == [0])
    #expect(abs(line.end - 5.014) < 0.0011)
    line.add([Float](repeating: 3, count: 100), at: line.end)
    #expect(line.sound(from: 5, count: 1) == [0])
    line.add([7], at: 2)
    #expect(line.sound(from: 2, count: 1) == [7])
}
