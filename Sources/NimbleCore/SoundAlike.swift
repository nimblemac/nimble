/// Writes words the way they roughly sound, so "closet" and "close it" come out the same. Instant, and needs no AI.
enum SoundAlike {
    private static let pairs: [(String, String)] = [("ph", "f"), ("th", "t"), ("sh", "s"), ("ch", "k"), ("ck", "k"), ("wh", "v"), ("qu", "kv"), ("x", "ks"), ("ce", "se"), ("ci", "si"), ("cy", "si")]
    private static let same: [Character: Character] = ["c": "k", "q": "k", "g": "k", "j": "k", "d": "t", "b": "p", "z": "s", "w": "v",
                                                       "e": "a", "i": "a", "o": "a", "u": "a", "y": "a"]

    static func key(_ words: String) -> String {
        var text = words.lowercased().filter { ($0.isLetter && $0.isASCII) || $0.isNumber }
        for (from, to) in pairs { text = text.replacing(from, with: to) }
        var key = ""
        for letter in text where letter != "h" {
            let sound = same[letter] ?? letter
            if key.last != sound { key.append(sound) }
        }
        return key
    }

    /// At most one sound added, lost or changed.
    static func isClose(_ one: String, _ other: String) -> Bool {
        let a = Array(one), b = Array(other)
        guard abs(a.count - b.count) <= 1 else { return false }
        let start = zip(a, b).prefix { $0 == $1 }.count
        let end = zip(a.reversed(), b.reversed()).prefix { $0 == $1 }.count
        return start + end >= max(a.count, b.count) - 1
    }

    /// Sounding alike isn't enough: "camera" and "gemini" do too. Fewer than a third of the letters may differ.
    static func isSpelledAlike(_ one: String, _ other: String) -> Bool {
        let a = letters(one), b = letters(other)
        var row = Array(0...b.count)
        for (i, letter) in a.enumerated() {
            var next = [i + 1]
            for (j, match) in b.enumerated() { next.append(min(next[j] + 1, row[j + 1] + 1, row[j] + (letter == match ? 0 : 1))) }
            row = next
        }
        return row[b.count] * 3 < max(a.count, b.count)
    }
    private static func letters(_ words: String) -> [Character] { words.lowercased().replacing("x", with: "ks").filter { $0.isLetter || $0.isNumber } }
}
