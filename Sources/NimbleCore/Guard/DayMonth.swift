import Foundation

/// A day without a year, read from what someone said or from what a page shows.
public struct DayMonth: Hashable, Sendable {
    public let day: Int, month: Int
    public init(_ day: Int, _ month: Int) { self.day = day; self.month = month }

    private static let names = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    public var text: String { "\(day) \(Self.names[month - 1])" }

    /// The days in a request, in the order they were said.
    public static func said(in text: String) -> [DayMonth] { written(in: text, readsBothSides: false) }

    /// Every day a page could mean. 3/9 counts as both 3 September and 9 March, because nobody can tell which.
    static func shown(in text: String) -> Set<DayMonth> {
        Set(written(in: text, readsBothSides: true) + numeric(in: text))
    }

    // MARK: Words

    private static let months: [String: Int] = {
        let all = [
            ["january", "jan", "januari", "januar", "janvier", "enero", "gennaio"],
            ["february", "feb", "februari", "februar", "février", "febrero", "febbraio"],
            ["march", "mar", "mars", "märz", "marzo", "maart"],
            ["april", "apr", "avril", "abril", "aprile"],
            ["may", "maj", "mai", "mayo", "maggio", "mei"],
            ["june", "jun", "juni", "juin", "junio", "giugno"],
            ["july", "jul", "juli", "juillet", "julio", "luglio"],
            ["august", "aug", "augusti", "août", "agosto", "augustus"],
            ["september", "sep", "sept", "septembre", "septiembre", "settembre"],
            ["october", "oct", "oktober", "okt", "octobre", "octubre", "ottobre"],
            ["november", "nov", "novembre", "noviembre"],
            ["december", "dec", "dezember", "dez", "décembre", "diciembre", "dicembre"],
        ]
        return Dictionary(uniqueKeysWithValues: all.enumerated().flatMap { index, names in names.map { ($0, index + 1) } })
    }()
    private static let ordinals = ["first", "second", "third", "fourth", "fifth", "sixth", "seventh", "eighth", "ninth", "tenth", "eleventh", "twelfth",
                                   "thirteenth", "fourteenth", "fifteenth", "sixteenth", "seventeenth", "eighteenth", "nineteenth", "twentieth"]
    private static let joiners: Set<String> = ["to", "until", "till", "through", "and", "bis", "au", "al", "tot", "en", "-", "–", "—"]
    private static let fillers: Set<String> = ["the", "of", "on", "mon", "tue", "wed", "thu", "fri", "sat", "sun"]

    private static func written(in text: String, readsBothSides: Bool) -> [DayMonth] {
        let words = tokens(text)
        var found: [DayMonth] = []
        for (place, word) in words.enumerated() {
            guard let month = months[word] else { continue }
            let before = days(in: words[..<place].reversed()).reversed()
            // "For 4 May 3" can be four people on 3 May or the other way round. Better no date than a wrong one.
            let isUnclear = !readsBothSides && !before.isEmpty && words[..<place].dropLast(before.count).last == "for" && !days(in: Array(words[(place + 1)...])).isEmpty
            if isUnclear { continue }
            let after = before.isEmpty || readsBothSides ? days(in: Array(words[(place + 1)...])) : []
            found += (Array(before) + after).map { DayMonth($0, month) }.filter { !found.contains($0) }
        }
        return found
    }

    /// Days right beside a month, such as the 9 and 11 in "9 to 11 March". Stops at anything else.
    private static func days(in words: some Sequence<String>) -> [Int] {
        var found: [Int] = [], isJoined = true
        for word in words {
            if fillers.contains(word) || (found.isEmpty && word == "-") { continue } // 09-Mar-2027
            if joiners.contains(word), !found.isEmpty, !isJoined { isJoined = true; continue }
            guard isJoined, let day = Int(word), (1...31).contains(day) else { break }
            found.append(day)
            isJoined = false
        }
        return found
    }

    /// Lowercase words, with every kind of day as a plain number.
    private static func tokens(_ text: String) -> [String] {
        let spaced = text.lowercased().replacing(/[-–—,]/) { " \($0.output) " }
        let words = spaced.split { !$0.isLetter && !$0.isNumber && !"-–—,".contains($0) }.map(String.init)
        var result: [String] = []
        for word in words {
            if let ordinal = ordinals.firstIndex(of: word) {
                let tens = result.last == "twenty" ? 20 : result.last == "thirty" ? 30 : 0
                if tens > 0 { result.removeLast() }
                result.append(String(tens + ordinal + 1))
            } else if word == "thirtieth" { result.append("30") } else if let digits = word.wholeMatch(of: /(\d{1,2})(?:st|nd|rd|th)/) {
                result.append(String(digits.1))
            } else { result.append(Int(word).map(String.init) ?? word) } // 09 is 9.
        }
        return result
    }

    // MARK: Numbers

    private static func numeric(in text: String) -> [DayMonth] {
        let years = text.matches(of: /\b\d{4}-(\d{1,2})-(\d{1,2})\b/).compactMap { valid(Int($0.2), Int($0.1)) }
        let others = text.matches(of: /\b(\d{1,2})[\/.\-](\d{1,2})[\/.\-](?:\d{4}|\d{2})\b/).flatMap {
            [valid(Int($0.1), Int($0.2)), valid(Int($0.2), Int($0.1))].compactMap { $0 }
        }
        return years + others
    }

    private static func valid(_ day: Int?, _ month: Int?) -> DayMonth? {
        guard let day, let month, (1...31).contains(day), (1...12).contains(month) else { return nil }
        return DayMonth(day, month)
    }
}
