import Foundation
import Testing
@testable import NimbleCore

private func sent(_ answers: SetupAnswers) throws -> String {
    let consent = try #require(SignUpConsent(terms: "t", acceptsTerms: true, isAdult: true, answers: answers))
    let encoder = JSONEncoder()
    encoder.outputFormatting = .sortedKeys
    return String(decoding: try encoder.encode(consent), as: UTF8.self)
}

@Test func everyAnswerIsSavedWithTheAccount() throws {
    let text = try sent(SetupAnswers(goal: .messages, heardFrom: .tiktok, work: .retired, hasLargeText: true))
    #expect(text == #"{"accepted_terms":"t","confirmed_adult":true,"goal":"messages","heard_from":"tiktok","larger_text":true,"work":"retired"}"#)
}

@Test func skippedAnswersAreLeftOut() throws {
    #expect(try sent(SetupAnswers()) == #"{"accepted_terms":"t","confirmed_adult":true}"#)
}

@Test func theReviewIsAskedForOnceAndOnlyAfterTwentyCommands() {
    #expect(!ReviewTime.isDue(commands: 19, hasAsked: false))
    #expect(ReviewTime.isDue(commands: 20, hasAsked: false) && ReviewTime.isDue(commands: 35, hasAsked: false))
    #expect(!ReviewTime.isDue(commands: 35, hasAsked: true))
}

@Test func aReviewNeedsStarsAndIsOnlyShownWithANameAndPermission() {
    #expect(Review(stars: 0, words: "", mayShow: false, name: "") == nil && Review(stars: 6, words: "", mayShow: false, name: "") == nil)
    #expect(Review(stars: 5, words: "Good", mayShow: true, name: "  ") == nil)
    #expect(Review(stars: 4, words: " Good ", mayShow: false, name: "Sam")?.name == "") // The name is only kept when it may be shown.
    #expect(Review(stars: 4, words: " Good ", mayShow: true, name: " Sam ")?.name == "Sam")
    #expect(Review(stars: 4, words: String(repeating: "a", count: 2000), mayShow: false, name: "")?.words.count == Review.longest)
}
