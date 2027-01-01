/// How long a message stays in the notch before it tucks away again.
public enum ReadingTime {
    private static let start = 1.2, perLetter = 0.04
    private static let message = 1.8...6.0, explanation = 7.0...14.0, question = 9.0

    /// A short "Opened Notes" goes quickly. A reason or a question stays long enough to read and answer.
    public static func seconds(for status: String, why: String = "") -> Double {
        let needed = start + Double(status.count + why.count) * perLetter
        if !why.isEmpty { return clamp(needed, explanation) }
        return status.hasSuffix("?") ? question : clamp(needed, message)
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double { min(max(value, range.lowerBound), range.upperBound) }
}
