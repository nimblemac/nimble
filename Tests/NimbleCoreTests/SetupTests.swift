import Testing
@testable import NimbleCore

@Test func peopleTryItBeforeTheyMakeAnAccount() {
    var facts = SetupStep.Facts(), seen: [SetupStep] = []
    let actions: [(inout SetupStep.Facts) -> Void] = [
        { $0.hasGoal = true }, { $0.canHear = true }, { $0.hasTried = true }, { $0.hasAccount = true }, { $0.canClick = true },
        { $0.canSee = true }, { $0.hasPlan = true }, { $0.hasAI = true }, { $0.hasFinished = true },
    ]
    for action in actions { seen.append(.next(facts)); action(&facts) }
    #expect(seen == [.welcome, .microphone, .practice, .signUp, .control, .pictures, .plan, .connect, .ready])
    #expect(SetupStep.next(facts) == .done)
}

@Test func loggingInSkipsTheIntroduction() {
    var facts = SetupStep.Facts()
    facts.hasAccount = true
    #expect(SetupStep.next(facts) == .microphone)
    facts.canHear = true
    #expect(SetupStep.next(facts) == .control)
}

@Test func someoneWhoLoggedOutIsNotIntroducedAgain() {
    var facts = SetupStep.Facts()
    facts.hasTried = true
    #expect(SetupStep.next(facts) == .signUp)
}

@Test func progressOnlyMovesForward() {
    let steps: [SetupStep] = [.goal, .microphone, .practice, .signUp, .control, .pictures, .plan, .connect, .ready]
    let values = steps.compactMap(\.progress)
    #expect(values == values.sorted() && values.count == steps.count && values.last == 1)
    #expect(SetupStep.welcome.progress == nil && SetupStep.done.progress == nil)
}

@Test func everyExampleIsShortEnoughToSay() {
    for goal in Goal.allCases { #expect(goal.examples.count == 3 && goal.examples.allSatisfy { $0.count <= 32 }) }
}
