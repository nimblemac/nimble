import Testing
@testable import NimbleCore

@Test func nimbleWorksOnceBeforeTheQuestionsAndTheAccount() {
    var facts = SetupStep.Facts(), seen: [SetupStep] = []
    let actions: [(inout SetupStep.Facts) -> Void] = [
        { $0.hasStarted = true }, { $0.canHear = true }, { $0.hasTried = true }, { $0.hasGoal = true }, { $0.hasSource = true }, { $0.hasWork = true }, { $0.hasTextSize = true }, { $0.hasAccount = true }, { $0.canClick = true }, { $0.hasStartUp = true }, { $0.hasAI = true },
        { $0.hasUsedFree = true }, { $0.hasPlan = true }, { $0.canSee = true }, { $0.hasFinished = true },
    ]
    for action in actions { seen.append(.next(facts)); action(&facts) }
    #expect(seen == [.welcome, .microphone, .practice, .goal, .source, .work, .textSize, .signUp, .control, .startUp, .connect, .done, .plan, .pictures, .ready])
    #expect(SetupStep.next(facts) == .done)
}

@Test func aNewAccountNeverSeesTheCardBeforeTheFreeCommands() {
    for tried in [true, false] {
        for hears in [true, false] {
            for clicks in [true, false] {
                var facts = SetupStep.Facts()
                facts.hasAccount = true; facts.hasTried = tried; facts.canHear = hears; facts.canClick = clicks
                #expect(SetupStep.next(facts) != .plan)
            }
        }
    }
}

@Test func someoneWithAPlanOnANewMacSkipsThePractice() {
    var facts = SetupStep.Facts()
    facts.hasAccount = true; facts.hasPlan = true
    #expect(SetupStep.next(facts) == .microphone)
    facts.canHear = true
    #expect(SetupStep.next(facts) == .control)
}

@Test func someoneWhoLoggedOutIsNotIntroducedAgain() {
    var facts = SetupStep.Facts()
    facts.knowsNimble = true
    #expect(SetupStep.next(facts) == .signUp)
}

@Test func sayingNotNowToTheAIAsksAgainOnlyOnceThereIsAPlan() {
    var facts = SetupStep.Facts()
    facts.hasAccount = true; facts.hasTried = true; facts.canHear = true; facts.canClick = true; facts.hasStartUp = true; facts.hasAnsweredAI = true
    #expect(SetupStep.next(facts) == .done)
    facts.hasPlan = true
    #expect(SetupStep.next(facts) == .connect)
}

@Test func progressOnlyMovesForward() {
    for part in [[SetupStep.microphone, .practice, .goal, .source, .work, .textSize, .signUp, .control, .startUp, .connect], [.pictures, .ready]] {
        let values = part.compactMap(\.progress)
        #expect(values == values.sorted() && values.count == part.count && values.last == 1 && values[0] >= 0.18)
    }
    #expect([SetupStep.welcome, .plan, .done].allSatisfy { $0.progress == nil })
}

@Test func everyExampleIsShortEnoughToSay() {
    for goal in Goal.allCases { #expect(goal.examples.count == 3 && goal.examples.allSatisfy { $0.count <= 32 }) }
}

@Test func skippingTheMicrophoneStillAsksForItAfterTheAccount() {
    var facts = SetupStep.Facts()
    facts.hasStarted = true; facts.hasTried = true // "Not now" counts as tried, so the questions come next.
    #expect(SetupStep.next(facts) == .goal)
    facts.hasAccount = true
    #expect(SetupStep.next(facts) == .microphone)
}

@Test func theFirstSuggestionsNeverNeedAnAI() {
    let instant = Set(Ideas.instant.flatMap(\.phrases))
    for goal in Goal.allCases { #expect(goal.tries.count == 3 && goal.tries.allSatisfy(instant.contains)) }
    #expect(Goal.fun.suggestion(after: 0) == Goal.fun.tries[0] && Goal.fun.suggestion(after: 4) == Goal.fun.tries[1])
}
