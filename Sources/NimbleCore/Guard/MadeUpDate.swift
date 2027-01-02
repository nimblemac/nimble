import Foundation

/// Catches a date the AI put in a search or a box although nobody said one.
public enum MadeUpDate {
    /// These mean a day without naming it, so a date in the answer is right.
    private static let daysWithoutDate: Set<String> = [
        "today", "tonight", "tomorrow", "yesterday", "date", "dates", "day", "days", "week", "weeks", "weekend", "month", "months", "year", "next", "christmas", "easter", "birthday",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "idag", "ikväll", "imorgon", "helgen", "nästa",
    ]

    /// The date as words, or nil when there is none, or a good reason for it.
    public static func found(in text: String, request: String, said: [DayMonth], screen: [String]) -> String? {
        let dates = DayMonth.shown(in: text)
        guard !dates.isEmpty, dates.isDisjoint(with: said) else { return nil }
        let words = Set(request.lowercased().split { !$0.isLetter }.map(String.init))
        guard words.isDisjoint(with: daysWithoutDate) else { return nil }
        let shown = screen.reduce(into: Set<DayMonth>()) { $0.formUnion(DayMonth.shown(in: $1)) }
        guard dates.isDisjoint(with: shown) else { return nil }
        return dates.min { ($0.month, $0.day) < ($1.month, $1.day) }?.text
    }
}
