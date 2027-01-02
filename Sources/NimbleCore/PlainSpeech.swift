import Foundation

/// Takes away the words people put around a request, so "could you open up YouTube for me please" is just "open youtube".
enum PlainSpeech {
    private static let endings = [
        " please", " thanks", " thank you", " for me", " real quick", " really quick", " right now", " quickly", " now", " instead",
        " in a new tab", " in another tab", " in a separate tab", " on a new tab", " in new tab", " in my browser", " in the browser", " on my mac", " on my computer",
        " in chrome", " in google chrome", " in safari", " real fast",
    ]
    private static let beginnings = [
        "would you ", "will you ", "can we ", "could we ", "let's ", "lets ", "just ", "then ", "and ", "so ", "um ", "uh ", "quickly ", "go ahead and ",
        "nimble, ", "nimble ", "hey ", "i want you to ", "i need you to ", "i'd like you to ", "i would like you to ", "help me ",
        "i want to ", "i wanna ", "i would like to ", "i'd like to ", "i need to ",
        "open a new tab and ", "open a new tab with ", "open new tab and ", "make a new tab and ", "new tab and ",
    ]
    /// Other ways of saying "open". The longest come first.
    private static let opening = [
        "let me open ", "let me check ",
        "navigate to ", "head over to ", "head to ", "go over to ", "go onto ", "go on to ", "go on ", "get me to ", "get me on ", "bring me to ", "take me over to ", "take me onto ",
        "opening ", "open up the ", "open up ", "pull open ", "load up ", "load ", "fire up ", "boot up ", "start up ", "put up ", "check out ", "bring up ", "pull up ",
        "log into ", "log in to ", "sign into ", "sign in to ", "jump to ", "jump into ", "hop on ",
    ]

    private static let showing = ["let me see ", "see "]

    static func cleaned(_ phrase: String) -> String {
        var text = phrase
        while true {
            let before = text
            for word in beginnings where text.hasPrefix(word) { text = String(text.dropFirst(word.count)) }
            for word in endings where text.hasSuffix(word) { text = String(text.dropLast(word.count)) }
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?"))
            if text == before { break }
        }
        for way in showing where text.hasPrefix(way) { return "show me " + text.dropFirst(way.count) }
        guard let way = opening.first(where: text.hasPrefix), text.count > way.count else { return text }
        return "open " + text.dropFirst(way.count)
    }
}
