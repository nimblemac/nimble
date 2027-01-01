/// The last moments of sound, findable by when they happened.
public struct SoundTimeline: Sendable {
    private let rate: Double, longest: Int
    private var samples: [Float] = []
    private var start = 0.0
    /// Clocks wobble a little. Anything bigger is a real gap.
    private static let wobble = 0.003

    public init(rate: Double, seconds: Double) {
        self.rate = rate
        longest = Int(rate * seconds)
    }

    public var end: Double { start + Double(samples.count) / rate }

    public mutating func add(_ new: [Float], at time: Double) {
        let gap = time - end
        if samples.isEmpty || gap > Double(longest) / rate || gap < -Self.wobble {
            samples = new // A new start, or the clock jumped back.
            start = time
        } else {
            if gap > Self.wobble { samples += [Float](repeating: 0, count: Int(gap * rate)) }
            samples += new
        }
        let extra = samples.count - longest
        guard extra > 0 else { return }
        samples.removeFirst(extra)
        start += Double(extra) / rate
    }

    /// Silence where nothing was noted.
    public func sound(from time: Double, count: Int) -> [Float] {
        let first = Int(((time - start) * rate).rounded())
        return (first..<(first + count)).map { samples.indices.contains($0) ? samples[$0] : 0 }
    }
}
