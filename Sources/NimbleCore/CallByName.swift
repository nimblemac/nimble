/// While the Mac plays music or a video, only words said to Nimble by name count.
public enum CallByName {
    /// Everything after the name. Nil when nobody called, empty when nothing has followed yet.
    public static func request(in text: String) -> String? {
        let words = text.split(separator: " ")
        guard let name = words.lastIndex(where: isName) else { return nil }
        return words[(name + 1)...].joined(separator: " ")
    }

    /// The name is never part of the request itself.
    public static func withoutName(_ text: String) -> String {
        let words = text.split(separator: " ")
        let greeting = words.first.map { ["hey", "ok", "okay", "hi"].contains(plain($0)) } ?? false
        guard let name = words.dropFirst(greeting ? 1 : 0).first, isName(name), words.count > (greeting ? 2 : 1) else { return text }
        return words.dropFirst(greeting ? 2 : 1).joined(separator: " ")
    }

    /// Over music the end of the name is often lost: nim, nimbo, nimbly.
    private static func isName(_ word: Substring) -> Bool { plain(word) == "nim" || plain(word).hasPrefix("nimb") }
    private static func plain(_ word: Substring) -> String { word.lowercased().filter(\.isLetter) }
}
