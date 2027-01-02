import Foundation

/// Reads "lunch with Anna tomorrow at 3" as something for a calendar.
struct EventTime: Equatable {
    let title: String
    /// The way Google Calendar writes it: start/end.
    let dates: String

    private static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]
    private static let usualLength = 60

    /// Nil when no day and no time was said, because then only a guess would be left.
    static func read(_ words: String, now: Date, calendar: Calendar = .current) -> EventTime? {
        var rest = " \(words) "
        func take(_ pattern: String) -> [String]? {
            guard let regex = try? NSRegularExpression(pattern: pattern), let found = regex.firstMatch(in: rest, range: NSRange(rest.startIndex..., in: rest)), let all = Range(found.range, in: rest) else { return nil }
            let parts = (1..<found.numberOfRanges).map { Range(found.range(at: $0), in: rest).map { String(rest[$0]) } ?? "" }
            rest.replaceSubrange(all, with: " ")
            return parts
        }
        var minutes = usualLength
        if let long = take(" for (an?|one|two|three|half an|\\d{1,3}) (hours?|minutes?) ") {
            let count = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3][long[0]] ?? Int(long[0]) ?? 1
            minutes = long[0] == "half an" ? 30 : long[1].hasPrefix("h") ? count * 60 : count
        }
        var clock: (hour: Int, minute: Int)?
        if let time = take(" (?:at |from )(\\d{1,2})(?:[:.](\\d{2}))?(?: ?o'clock)?(?: ?([ap])\\.?m\\.?)?(?= )") ?? take(" ()(\\d{1,2})(?:[:.](\\d{2}))? ?([ap])\\.?m\\.?(?= )").map({ [$0[1], $0[2], $0[3]] }) {
            guard var hour = Int(time[0]), hour < 24 else { return nil }
            let isLate = time[2] == "p" || (time[2].isEmpty && (1...7).contains(hour)) // "At 3" is the afternoon.
            if isLate, hour < 12 { hour += 12 } else if time[2] == "a", hour == 12 { hour = 0 }
            clock = (hour, Int(time[1]) ?? 0)
        } else if take(" at noon ") != nil { clock = (12, 0) } else if take(" at midnight ") != nil { clock = (0, 0) }

        let today = calendar.startOfDay(for: now)
        var day: Date?
        if let word = take(" (?:on |for )?(today|tonight|tomorrow) (?:morning |afternoon |evening |night )?")?[0] {
            day = calendar.date(byAdding: .day, value: word == "tomorrow" ? 1 : 0, to: today)
        } else if let word = take(" (?:on |for )?(?:(?:this|next) )?(\(weekdays.joined(separator: "|"))) ")?[0], let wanted = weekdays.firstIndex(of: word) {
            let ahead = (wanted + 1 - calendar.component(.weekday, from: today) + 7) % 7
            day = calendar.date(byAdding: .day, value: ahead == 0 ? 7 : ahead, to: today)
        } else if let said = DayMonth.said(in: rest).first {
            day = said.next(after: today, calendar: calendar)
            _ = take(" (?:on |for )?(?:the )?(?:[a-z]+ \\d{1,2}(?:st|nd|rd|th)?|\\d{1,2}(?:st|nd|rd|th)?(?: of)? [a-z]+) ")
        }
        guard day != nil || clock != nil, let date = day ?? today as Date? else { return nil }

        let title = rest.replacing(/\s+/, with: " ").trimmingCharacters(in: .whitespaces)
        let form = DateFormatter()
        (form.locale, form.calendar, form.timeZone) = (Locale(identifier: "en_US_POSIX"), calendar, calendar.timeZone)
        func write(_ date: Date, _ format: String) -> String { form.dateFormat = format; return form.string(from: date) }
        let name = title.prefix(1).uppercased() + title.dropFirst()
        guard let clock, let start = calendar.date(bySettingHour: clock.hour, minute: clock.minute, second: 0, of: date) else {
            return .init(title: name, dates: "\(write(date, "yyyyMMdd"))/\(write(calendar.date(byAdding: .day, value: 1, to: date) ?? date, "yyyyMMdd"))")
        }
        let end = start.addingTimeInterval(Double(minutes) * 60)
        return .init(title: name, dates: "\(write(start, "yyyyMMdd'T'HHmmss"))/\(write(end, "yyyyMMdd'T'HHmmss"))")
    }
}

extension DayMonth {
    /// The first time this day comes around, today included.
    func next(after today: Date, calendar: Calendar = .current) -> Date? {
        let year = calendar.component(.year, from: today)
        return [year, year + 1].compactMap { year -> Date? in
            guard let date = calendar.date(from: DateComponents(year: year, month: month, day: day)), calendar.component(.day, from: date) == day else { return nil }
            return date
        }.first { $0 >= calendar.startOfDay(for: today) }
    }
}

/// The dates and guests for a hotel, when that is all that was said.
enum Stay {
    struct Found: Equatable { let query: String }
    private static let counts = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6]
    private static let known: Set<String> = ["from", "to", "until", "till", "through", "and", "for", "the", "of", "on", "nights", "night", "people", "adults", "adult", "guests", "guest", "person", "persons", "between", "a", "us"]

    static func read(_ words: String, now: Date = .now) -> Found? {
        let days = DayMonth.said(in: words), rest = words.replacing(/(\d+|one|two|three|four|five|six) (?:people|adults?|guests?|persons?|nights?)/, with: "")
        guard (1...2).contains(days.count), let first = days[0].next(after: now) else { return nil }
        let nights = count(words, "nights?")
        guard let last = days.count == 2 ? days[1].next(after: first) : nights.flatMap({ Calendar.current.date(byAdding: .day, value: $0, to: first) }), last > first else { return nil }
        let left = rest.split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { !known.contains($0) && !$0.contains(where: \.isNumber) && DayMonth.said(in: "1 \($0)").isEmpty }
        guard left.isEmpty else { return nil }
        let form = DateFormatter()
        (form.locale, form.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyyy-MM-dd")
        return Found(query: "&checkin=\(form.string(from: first))&checkout=\(form.string(from: last))" + (count(words, "(?:people|adults?|guests?|persons?)").map { "&group_adults=\($0)&no_rooms=1" } ?? ""))
    }

    private static func count(_ words: String, _ kind: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: "(\\d{1,2}|one|two|three|four|five|six) \(kind)\\b"), let found = regex.firstMatch(in: words, range: NSRange(words.startIndex..., in: words)),
              let part = Range(found.range(at: 1), in: words).map({ String(words[$0]) }) else { return nil }
        return Int(part) ?? counts[part]
    }
}
