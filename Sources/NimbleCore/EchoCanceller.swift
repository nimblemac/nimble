import Accelerate

/// Removes the Mac's own sound from what the microphone hears.
///
/// It learns how played sound travels from the speakers to the microphone, predicts that echo and subtracts it.
/// One filter keeps learning, the other does the work and is only replaced by a better one, so a voice can't spoil it.
public final class EchoCanceller {
    public static let sampleRate = 16_000.0
    public static let block = 128
    private static let size = block * 2, bins = block + 1
    private static let parts = 8 // 64 ms of echo. Longer filters learned slower and removed less.
    private static let step: Float = 0.5
    private static let smoothing: Float = 0.9
    private static let betterBy: Float = 0.9
    private static let lostBy: Float = 4
    private static let hopeless: Float = 2
    private static let quiet: Float = 1e-4
    /// Learn less from tones where the microphone hears much more than the Mac plays. That is somebody else.
    private static let caution: Float = 10
    /// How hard to press down what is left of the echo, compared with how much is usually left.
    private static let pressure: Float = 4
    private static let leftRise: Float = 1.004, leftSmoothing: Float = 0.8
    private static let lowestGain: Float = 0.03
    /// Quieter than this, the Mac is playing nothing worth removing.
    private static let audible: Float = 1e-3
    /// The room's own hum is learned slowly upward and quickly downward, so a voice is not taken for it.
    private static let humRise: Float = 0.002, humFall: Float = 0.1

    private let fourier = Fourier(size: EchoCanceller.size)
    private var played: [Spectrum]
    private var working: [Spectrum]
    private var learning: [Spectrum]
    private var lastPlayed: [[Float]]
    private var workingError: Float = 0, learningError: Float = 0, heardPower: Float = 0
    private var lastClean = [Float](repeating: 0, count: EchoCanceller.block)
    private var lastEcho = [Float](repeating: 0, count: EchoCanceller.block)
    private var hum = [Float](repeating: 0, count: EchoCanceller.bins)
    private var sinceSound = 0, soundHeard = 0, soundSoFar = 0
    private var hasLearned = false
    /// A short beep is not worth changing anything for.
    private static let shortSound = Int(0.5 * sampleRate) / block
    private static let afterSound = Int(1.5 * sampleRate) / block
    /// With headphones nothing reaches the microphone, and by now that is clear.
    private static let enoughToKnow = Int(3 * sampleRate) / block
    private static let clearlyBetter: Float = 0.7
    /// The share of the echo that is left in each tone. A voice only adds to it, so the lowest seen is the truth.
    private var left = [Float](repeating: 1, count: EchoCanceller.bins)
    private var usualClean = [Float](repeating: 0, count: EchoCanceller.bins), usualEcho = [Float](repeating: 0, count: EchoCanceller.bins)
    private var overlap = [Float](repeating: 0, count: EchoCanceller.block)
    private let window: [Float] = (0..<EchoCanceller.size).map { sin(.pi * (Float($0) + 0.5) / Float(EchoCanceller.size)) }

    /// Left and right speakers reach the microphone differently, so each has its own filter.
    public init(channels: Int = 2) {
        let nothing = [Spectrum](repeating: Spectrum(Self.bins), count: Self.parts * channels)
        played = nothing
        working = nothing
        learning = nothing
        lastPlayed = .init(repeating: .init(repeating: 0, count: Self.block), count: channels)
    }

    /// The Mac plays something through its speakers, or did a moment ago.
    public var isPlayingAloud: Bool {
        soundHeard > Self.shortSound && sinceSound < Self.afterSound && (hasLearned || soundSoFar < Self.enoughToKnow)
    }

    /// Every block is `block` samples long and from the same moment, one for each speaker. The answer is one block behind.
    public func clean(heard: [Float], played sound: [[Float]]) -> [Float] {
        played = lastPlayed.indices.flatMap { channel -> [Spectrum] in
            let first = channel * Self.parts
            return [fourier.forward(lastPlayed[channel] + sound[channel])] + played[first..<(first + Self.parts - 1)]
        }
        lastPlayed = sound
        sinceSound = sound.contains { vDSP.rootMeanSquare($0) > Self.audible } ? 0 : sinceSound + 1
        soundHeard = sinceSound == 0 ? soundHeard + 1 : sinceSound < Self.afterSound ? soundHeard : 0
        soundSoFar += sinceSound == 0 ? 1 : 0
        let echo = predict(working), guess = predict(learning)
        let clean = vDSP.subtract(heard, echo), attempt = vDSP.subtract(heard, guess)
        learn(from: attempt)
        pickBetter(clean, attempt, heard)
        // Taking sound away can't make it louder. If it does, the filter is wrong for now.
        let isWorse = workingError > heardPower
        return suppress(isWorse ? heard : clean, isWorse ? heard : echo)
    }

    private func predict(_ filter: [Spectrum]) -> [Float] {
        var sum = Spectrum(Self.bins)
        for part in played.indices { sum.add(played[part], times: filter[part]) }
        return Array(fourier.backward(sum)[Self.block...])
    }

    private func learn(from error: [Float]) {
        var power = [Float](repeating: Self.quiet * Float(Self.size), count: Self.bins)
        for part in played { vDSP.add(power, part.power, result: &power) }
        let wrong = fourier.forward([Float](repeating: 0, count: Self.block) + error)
        vDSP.add(power, vDSP.multiply(Self.caution, wrong.power), result: &power)
        for part in played.indices {
            let change = wrong.timesConjugate(of: played[part], scaledBy: vDSP.divide(Self.step, power))
            var shape = fourier.backward(change)
            for index in Self.block..<Self.size { shape[index] = 0 }
            learning[part].add(fourier.forward(shape))
        }
    }

    private func pickBetter(_ clean: [Float], _ attempt: [Float], _ heard: [Float]) {
        heardPower = Self.smoothing * heardPower + (1 - Self.smoothing) * vDSP.sumOfSquares(heard)
        workingError = Self.smoothing * workingError + (1 - Self.smoothing) * vDSP.sumOfSquares(clean)
        learningError = Self.smoothing * learningError + (1 - Self.smoothing) * vDSP.sumOfSquares(attempt)
        if learningError < workingError * Self.betterBy {
            working = learning
            workingError = learningError
            if sinceSound == 0, workingError < heardPower * Self.clearlyBetter { hasLearned = true }
        } else if learningError > workingError * Self.lostBy {
            learning = working
            learningError = workingError
        }
        if workingError > heardPower * Self.hopeless { forget() }
    }

    private func noteLeftover(_ heard: [Float], _ expected: [Float]) {
        guard sinceSound == 0 else { return }
        for bin in left.indices {
            usualClean[bin] = Self.leftSmoothing * usualClean[bin] + (1 - Self.leftSmoothing) * max(0, heard[bin] - hum[bin])
            usualEcho[bin] = Self.leftSmoothing * usualEcho[bin] + (1 - Self.leftSmoothing) * expected[bin]
            guard usualEcho[bin] > hum[bin] * 0.1 + 1e-9 else { continue }
            left[bin] = min(1, left[bin] * Self.leftRise, max(0.003, usualClean[bin] / usualEcho[bin]))
        }
    }

    private func learnHum(_ heard: [Float]) {
        for bin in hum.indices {
            let isLouder = heard[bin] > hum[bin] && hum[bin] > 0
            hum[bin] += (heard[bin] - hum[bin]) * (isLouder ? Self.humRise : Self.humFall)
        }
    }

    private func forget() {
        working = working.map { _ in Spectrum(Self.bins) }
        learning = working
        workingError = heardPower
        learningError = heardPower
    }

    /// Speakers distort a little, so some echo is always left. Turn down the tones where it dominates.
    private func suppress(_ clean: [Float], _ echo: [Float]) -> [Float] {
        var sound = fourier.forward(vDSP.multiply(lastClean + clean, window))
        let expected = fourier.forward(vDSP.multiply(lastEcho + echo, window)).power, heard = sound.power
        lastClean = clean
        lastEcho = echo
        if sinceSound > Self.parts { learnHum(heard) }
        noteLeftover(heard, expected)
        let gains = (0..<Self.bins).map { max(Self.lowestGain, 1 - Self.pressure * left[$0] * expected[$0] / (heard[$0] + 1e-9)) }
        sound.scale(gains)
        // Put the room's hum back where echo was taken out. Sudden silence would sound like a pause, and its end like a word.
        for bin in 1..<Self.bins where gains[bin] < 1 {
            let level = (hum[bin] * (1 - gains[bin] * gains[bin]) / 2).squareRoot()
            sound.real[bin] += .random(in: -1...1) * level * 1.7
            sound.imaginary[bin] += .random(in: -1...1) * level * 1.7
        }
        let shaped = vDSP.multiply(fourier.backward(sound), window)
        let result = vDSP.add(overlap, Array(shaped[..<Self.block]))
        overlap = Array(shaped[Self.block...])
        return result
    }
}

/// The tones in a short piece of sound.
struct Spectrum {
    var real: [Float], imaginary: [Float]

    init(_ count: Int) { real = .init(repeating: 0, count: count); imaginary = real }
    init(real: [Float], imaginary: [Float]) { self.real = real; self.imaginary = imaginary }

    var power: [Float] { vDSP.add(vDSP.square(real), vDSP.square(imaginary)) }

    mutating func add(_ other: Spectrum) {
        vDSP.add(real, other.real, result: &real)
        vDSP.add(imaginary, other.imaginary, result: &imaginary)
    }
    mutating func add(_ a: Spectrum, times b: Spectrum) {
        for bin in real.indices {
            real[bin] += a.real[bin] * b.real[bin] - a.imaginary[bin] * b.imaginary[bin]
            imaginary[bin] += a.real[bin] * b.imaginary[bin] + a.imaginary[bin] * b.real[bin]
        }
    }
    func timesConjugate(of other: Spectrum, scaledBy scale: [Float]) -> Spectrum {
        var result = Spectrum(real.count)
        for bin in real.indices {
            result.real[bin] = scale[bin] * (real[bin] * other.real[bin] + imaginary[bin] * other.imaginary[bin])
            result.imaginary[bin] = scale[bin] * (imaginary[bin] * other.real[bin] - real[bin] * other.imaginary[bin])
        }
        return result
    }
    mutating func scale(_ gains: [Float]) { real = vDSP.multiply(real, gains); imaginary = vDSP.multiply(imaginary, gains) }
}

/// Turns sound into tones and back.
struct Fourier {
    private let size: Int
    private let there: vDSP.DiscreteFourierTransform<Float>, back: vDSP.DiscreteFourierTransform<Float>

    init(size: Int) {
        self.size = size
        // These sizes are always supported.
        there = try! .init(count: size, direction: .forward, transformType: .complexComplex, ofType: Float.self)
        back = try! .init(count: size, direction: .inverse, transformType: .complexComplex, ofType: Float.self)
    }

    func forward(_ sound: [Float]) -> Spectrum {
        let all = there.transform(real: sound, imaginary: [Float](repeating: 0, count: size))
        return Spectrum(real: Array(all.real[...(size / 2)]), imaginary: Array(all.imaginary[...(size / 2)]))
    }
    func backward(_ tones: Spectrum) -> [Float] {
        let mirrored = (1..<(size / 2)).reversed()
        let all = back.transform(real: tones.real + mirrored.map { tones.real[$0] },
                                 imaginary: tones.imaginary + mirrored.map { -tones.imaginary[$0] })
        return vDSP.divide(all.real, Float(size))
    }
}
