/// Fixed phrases with one meaning. These can run before the speaker pauses.
enum Phrasebook {
    static let fixed: [String: Command] = [
        "stop": .stop, "cancel": .stop, "never mind": .stop,
        "show numbers": .showNumbers, "show labels": .showNumbers,
        "scroll down": .scroll(.down, .page), "page down": .scroll(.down, .page),
        "scroll up": .scroll(.up, .page), "page up": .scroll(.up, .page),
        "scroll down a little": .scroll(.down, .small), "scroll up a little": .scroll(.up, .small),
        "scroll to the bottom": .scroll(.down, .end), "scroll to bottom": .scroll(.down, .end),
        "scroll to the top": .scroll(.up, .end), "scroll to top": .scroll(.up, .end),
        "new tab": .press(.init("t", [.command])), "new tag": .press(.init("t", [.command])),
        "new tabs": .press(.init("t", [.command])), "close tab": .press(.init("w", [.command])),
        "close window": .press(.init("w", [.command])), "new window": .press(.init("n", [.command])),
        "go back": .press(.init("[", [.command])), "go forward": .press(.init("]", [.command])),
        "undo that": .undoLast, "undo this": .undoLast, "undo it": .undoLast, "undo what you did": .undoLast, "undo the last thing": .undoLast,
        "take that back": .undoLast, "take it back": .undoLast, "put it back": .undoLast, "put that back": .undoLast,
        "close it": .closeLast, "close that": .closeLast, "close this": .closeLast, "close it again": .closeLast, "close it up": .closeLast, "close it down": .closeLast, "close it out": .closeLast,
        "close that again": .closeLast, "close the page": .closeLast, "close that page": .closeLast, "close what you opened": .closeLast, "close what you just opened": .closeLast, "shut it": .closeLast, "exit it": .closeLast, "exit that": .closeLast,
        "undo": .press(.init("z", [.command])), "redo": .press(.init("z", [.command, .shift])),
        "copy": .press(.init("c", [.command])), "paste": .press(.init("v", [.command])),
        "select all": .press(.init("a", [.command])), "save": .press(.init("s", [.command])),
        "next tab": .press(.init("tab", [.control])),
        "previous tab": .press(.init("tab", [.control, .shift])),
        "move window left": .placeWindow(.left), "move window to the left": .placeWindow(.left),
        "move window right": .placeWindow(.right), "move window to the right": .placeWindow(.right),
        "full screen": .placeWindow(.full), "maximize": .placeWindow(.full),
        "maximize window": .placeWindow(.full), "center window": .placeWindow(.center),
        "minimize": .placeWindow(.minimize), "minimize window": .placeWindow(.minimize),
        "refresh": .press(.init("r", [.command])), "refresh the page": .press(.init("r", [.command])),
        "reload": .press(.init("r", [.command])), "reload the page": .press(.init("r", [.command])),
        "zoom in": .press(.init("=", [.command])), "zoom out": .press(.init("-", [.command])),
        "reopen tab": .press(.init("t", [.command, .shift])), "close this tab": .press(.init("w", [.command])),
        "open a new tab": .press(.init("t", [.command])), "keep scrolling": .scroll(.down, .page),
        "play": .media(.playPause), "pause": .media(.playPause), "resume": .media(.playPause),
        "play music": .media(.playPause), "pause music": .media(.playPause), "pause the music": .media(.playPause), "pause the video": .media(.playPause),
        "next song": .media(.next), "skip": .media(.next), "skip song": .media(.next), "skip this song": .media(.next),
        "previous song": .media(.previous), "last song": .media(.previous),
        "take a screenshot": .press(.init("3", [.command, .shift])), "screenshot": .press(.init("3", [.command, .shift])),
        "lock my mac": .press(.init("q", [.command, .control])), "lock the screen": .press(.init("q", [.command, .control])),
        "hide window": .press(.init("h", [.command])), "hide this window": .press(.init("h", [.command])),
        "move this to the left": .placeWindow(.left), "move this to the right": .placeWindow(.right),
        "move it to the left": .placeWindow(.left), "move it to the right": .placeWindow(.right),
        "make this full screen": .placeWindow(.full), "make it full screen": .placeWindow(.full),
        "turn the volume up": .volume(.up), "turn up the volume": .volume(.up), "turn it up": .volume(.up),
        "turn the volume down": .volume(.down), "turn down the volume": .volume(.down), "turn it down": .volume(.down),
        "volume up": .volume(.up), "louder": .volume(.up),
        "volume down": .volume(.down), "quieter": .volume(.down), "mute": .volume(.mute),
    ]

    /// People often go on after these, such as "save it as a PDF", so they wait for the end of the sentence.
    static let oftenContinued: Set<String> = ["save", "copy", "paste", "refresh", "reload", "zoom in", "zoom out", "minimize", "maximize",
                                               "play", "pause", "resume", "skip", "screenshot", "play music", "take a screenshot",
                                               "new tab", "new tabs", "open a new tab", "close it", "close that", "close this", "shut it", "exit it", "exit that"]

    static let keys: [String: String] = [
        "enter": "return", "return": "return", "tab": "tab", "space": "space",
        "escape": "escape", "delete": "delete", "backspace": "delete",
        "up": "up", "down": "down", "left": "left", "right": "right",
    ]
    static let modifiers: [String: Modifier] = [
        "command": .command, "cmd": .command, "shift": .shift,
        "option": .option, "alt": .option, "control": .control, "ctrl": .control,
    ]
    static let numbers: [String: Int] = Dictionary(uniqueKeysWithValues: zip(
        ["one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"], 1...10))
    /// Words speech recognition often confuses at the start of a command.
    static let mishearings = ["clig ": "click ", "clic ": "click ", "klick ": "click "]
    static let fillers = ["hey", "hi", "ok", "okay", "nimble", "please", "can you", "could you", "now", "actually", "alright", "all right", "no wait", "no", "wait", "oh", "hold on", "sorry", "well", "um", "uh", "hmm", "yeah", "so", "instead", "i said", "i meant", "i mean", "try to", "try and", "yo", "maybe", "hey there", "alright then"]
}
