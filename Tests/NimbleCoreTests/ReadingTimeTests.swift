import Testing
@testable import NimbleCore

@Suite struct ReadingTimeTests {
    @Test func shortNewsGoesQuickly() {
        #expect(ReadingTime.seconds(for: "Got it") < 2)
        #expect(ReadingTime.seconds(for: "Opened Notes · 4 free left") < 2.5)
    }
    @Test func longerNewsStaysLonger() {
        #expect(ReadingTime.seconds(for: String(repeating: "a", count: 60)) > ReadingTime.seconds(for: "Opened Notes"))
        #expect(ReadingTime.seconds(for: String(repeating: "a", count: 900)) == 6)
    }
    @Test func reasonsAndQuestionsCanBeReadAndAnswered() {
        #expect(ReadingTime.seconds(for: "I couldn't finish", why: "No.") >= 7)
        #expect(ReadingTime.seconds(for: "Which dates?") >= 8)
    }
}
