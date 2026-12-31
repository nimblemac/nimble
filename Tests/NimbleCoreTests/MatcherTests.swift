import Testing
@testable import NimbleCore

@Test func matcherPrefersExactThenPrefixThenWords() {
    let labels = ["Sign in with email", "Sign In", "Design inbox", "Settings"]
    #expect(LabelMatcher.best("sign in", in: labels) == .one(1))
    #expect(LabelMatcher.best("sign in with", in: labels) == .one(0))
    #expect(LabelMatcher.best("settings button", in: labels) == .one(3))
    #expect(LabelMatcher.best("checkout", in: labels) == .none)
}

@Test func matcherReportsTiesInsteadOfGuessing() {
    #expect(LabelMatcher.best("reply", in: ["Reply", "Forward", "Reply"]) == .many([0, 2]))
}

@Test func searchDoesNotSwallowAFollowingCommand() {
    let parser = CommandParser(appNames: ["Mail"])
    #expect(parser.parse("search for cats and open mail") == .local([.searchWeb("cats"), .openApp("Mail")]))
    #expect(parser.parse("search for cats and dogs") == .local([.searchWeb("cats and dogs")]))
}

@Test func spokenNumbersMatchDigits() {
    #expect(LabelMatcher.best("seven button", in: ["6", "7", "All Clear"]) == .one(1))
    #expect(LabelMatcher.best("7", in: ["17", "7"]) == .one(1))
}
