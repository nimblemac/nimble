import Foundation

/// The small things people ask for all day. Each one goes straight to the Mac or the right page, with no AI.
extension QuickRequest {
    private static func open(_ address: String) -> QuickRequest { .init(command: .openURL(address), isWhole: true) }
    private static func mac(_ action: MacAction) -> QuickRequest { .init(command: .mac(action), isWhole: true) }
    private static func keys(_ key: String, _ modifiers: Set<Modifier> = []) -> QuickRequest { .init(command: .press(.init(key, modifiers)), isWhole: true) }
    private static func inBrowser(_ key: String, _ modifiers: Set<Modifier>) -> QuickRequest { .init(commands: [.mac(.browser), .press(.init(key, modifiers))], isWhole: true) }
    private static func fits(_ pattern: String, _ phrase: String) -> Bool { match(pattern, phrase) != nil }
    private static func capital(_ text: String) -> String { text.prefix(1).uppercased() + text.dropFirst() }

    // MARK: The Mac

    static func macThing(_ phrase: String) -> QuickRequest? {
        if let level = match("(?:(?:set|turn|put|change)(?: the)? )?(?:volume|sound)(?: up| down)?(?: to| at)? (\\d{1,3})(?: ?percent| ?%)?", phrase).flatMap({ Int($0[0]) }), level <= 100 { return mac(.volume(level)) }
        if fits("(?:max|maximum|full)(?: the)? volume|(?:turn |set |put )?(?:the )?(?:volume|sound) (?:all the way up|to (?:the )?max(?:imum)?)|turn it all the way up|volume max", phrase) { return mac(.volume(100)) }
        if fits("unmute(?: it| the sound| my mac| the volume)?|turn (?:the )?sound (?:back )?on|turn on (?:the )?sound", phrase) { return mac(.unmute) }
        if fits("mute(?: it| the sound| my mac| the volume| my computer| everything)|turn (?:the )?sound off|turn off (?:the )?sound|silence|quiet|shh+|be quiet", phrase) { return .init(command: .volume(.mute), isWhole: true) }
        if fits("(?:make it |make the (?:music|sound|video) |a (?:bit|little) )?louder|(?:turn|crank) (?:the )?(?:music|sound|volume) up|(?:turn|crank) up (?:the )?(?:music|sound)|i can't hear (?:it|anything)", phrase) { return .init(command: .volume(.up), isWhole: true) }
        if fits("(?:make it |make the (?:music|sound|video) |a (?:bit|little) )?(?:quieter|softer)|turn (?:the )?(?:music|sound|volume) down|turn down (?:the )?(?:music|sound)|(?:it's )?too loud", phrase) { return .init(command: .volume(.down), isWhole: true) }
        let screen = "(?:the |my )?(?:screen|display|brightness)"
        if fits("(?:turn|put) up \(screen)|(?:turn|put) \(screen) up|make \(screen) brighter|brighter|brightness up|(?:increase|raise) \(screen)|(?:the screen is |it's )?too dark", phrase) { return mac(.brighter) }
        if fits("(?:turn|put) down \(screen)|(?:turn|put) \(screen) down|make \(screen) (?:darker|dimmer)|dim \(screen)|darker|dimmer|brightness down|(?:decrease|lower) \(screen)|(?:the screen is |it's )?too bright", phrase) { return mac(.darker) }
        if fits("(?:turn on|switch to|enable|go to|use|put on|activate|set) (?:the )?dark (?:mode|theme)|dark mode(?: on)?|turn dark mode on|turn off light mode|make (?:it|my mac|everything) dark", phrase) { return mac(.darkMode(true)) }
        if fits("(?:turn on|switch to|enable|go to|use|put on|activate|set) (?:the )?light (?:mode|theme)|light mode(?: on)?|(?:turn off|disable|exit) dark mode|turn dark mode off|dark mode off", phrase) { return mac(.darkMode(false)) }
        if fits("turn (?:off (?:the |my )?wi-?fi|(?:the |my )?wi-?fi off)|disconnect (?:from )?(?:the )?wi-?fi|wi-?fi off", phrase) { return mac(.wifi(false)) }
        if fits("turn (?:on (?:the |my )?wi-?fi|(?:the |my )?wi-?fi (?:back )?on)|wi-?fi on", phrase) { return mac(.wifi(true)) }
        if fits("(?:show|go to|show me) (?:the |my )?desktop|(?:hide|minimize|minimise) (?:everything|all|all windows|all the windows|all my windows|all apps)|clear (?:the |my )?screen", phrase) { return mac(.hideAll) }
        let computer = "(?:(?:my |the |this )?(?:mac|macbook|computer|laptop|screen|pc))"
        if fits("lock(?: \(computer)| it)", phrase) { return keys("q", [.command, .control]) }
        if fits("(?:put )?\(computer) to sleep|put \(computer) to sleep|sleep \(computer)", phrase) { return mac(.sleep) }
        if fits("(?:restart|reboot)(?: \(computer))?", phrase) { return mac(.power(.restart)) }
        if fits("(?:shut ?down|turn off|power off|switch off)(?: \(computer))|turn \(computer) off|shut \(computer) down|shut ?down", phrase) { return mac(.power(.shutDown)) }
        if fits("(?:log|sign) out of \(computer)|log me out of \(computer)", phrase) { return mac(.power(.logOut)) }
        if fits("empty (?:the |my )?(?:trash|bin|trash can)", phrase) { return .init(commands: [.openApp("Finder"), .press(.init("delete", [.command, .shift]))], isWhole: true) }
        if fits("(?:open|start|show|use) (?:the |my )?(?:camera|webcam)|take (?:a |my )?(?:picture|photo|selfie)(?: of me)?", phrase) { return .init(command: .openApp("Photo Booth"), isWhole: true) }
        if fits("(?:start |do |make )?(?:a )?(?:screen recording|recording (?:the |my )?screen)|record (?:the |my )?screen|start recording(?: (?:the |my )?screen)?", phrase) { return keys("5", [.command, .shift]) }
        if fits("(?:take )?(?:a )?screenshot (?:of )?(?:a part|part|an area|a piece|some)(?: of (?:the |my )?screen)?", phrase) { return keys("4", [.command, .shift]) }
        if fits("(?:take )?(?:a )?screenshot of (?:the |my |this )?(?:whole |entire )?(?:screen|page)|screenshot (?:this|it)|take a screen shot|capture (?:the |my )?screen", phrase) { return keys("3", [.command, .shift]) }
        if fits("(?:take )?(?:a )?screenshot of (?:this|the|my) window", phrase) { return .init(commands: [.press(.init("4", [.command, .shift])), .press(.init("space"))], isWhole: true) }
        if fits("(?:make|create|add)(?: me)?(?: a)?(?: new)? folder|new folder", phrase) { return .init(commands: [.openApp("Finder"), .press(.init("n", [.command, .shift]))], isWhole: true) }
        if let place = match("(?:make|create|add)(?: me)?(?: a)?(?: new)? folder (?:on|in)(?: my| the)? (.+)", phrase).flatMap({ MacPlaces.address($0[0]) }) { return .init(commands: [.openURL(place), .press(.init("n", [.command, .shift]))], isWhole: true) }
        if fits("(?:start|open|set)(?: a| the)? (?:stopwatch|stop watch)", phrase) { return .init(command: .openApp("Clock"), isWhole: true) }
        if fits("(?:set|start|make)(?: me)?(?: a| the)? timer", phrase) { return mac(.say("For how long? Say “timer for 10 minutes”")) }
        if fits("update (?:my |all my |the |all )?apps|(?:check for )?app updates", phrase) { return open("macappstore://showUpdatesPage") }
        if fits("free up (?:some )?(?:space|storage)|(?:my )?(?:mac|disk|computer) is full", phrase), let page = MacPlaces.address("storage settings") { return open(page) }
        return telling(phrase) ?? window(phrase)
    }

    private static func telling(_ phrase: String) -> QuickRequest? {
        if fits("what time is it(?: now)?|what's the time|what is the time|tell me the time|(?:the )?time(?: please)?", phrase) { return mac(.tell(.time)) }
        if fits("what day is it(?: today)?|what(?:'s| is) (?:today's date|the date(?: today)?|today)|what date is it(?: today)?|what's the day today", phrase) { return mac(.tell(.day)) }
        if fits("(?:what's|what is|how's|how is|check|show)(?: my| the)? battery(?: level| life| percentage)?(?: at)?|how much battery(?: do i have)?(?: left)?|battery(?: level)?|what's my battery at", phrase) { return mac(.tell(.battery)) }
        if fits("how much (?:storage|space|disk space|room)(?: do i have)?(?: left)?(?: on \\w+ \\w+)?|(?:check|show)(?: my| the)? (?:storage|disk space)", phrase) { return mac(.tell(.storage)) }
        if fits("(?:help(?: me)?|what can (?:you|i) (?:do|say|ask)|what do you do|how do(?:es)? (?:this|you|nimble) work|who are you|what are you)", phrase) { return mac(.say("Try “open YouTube”, “play some jazz” or “close it”")) }
        if fits("(?:thanks?(?: you)?|thank you)(?: so much| very much| a lot)?|(?:good|nice|great) (?:job|work|one)|perfect|awesome|i love you|you're the best", phrase) { return mac(.say("Anytime")) }
        if fits("(?:are you (?:there|listening|awake)|can you hear me|do you hear me|test(?:ing)?|hello nimble|is this on)", phrase) { return mac(.say("I hear you")) }
        if fits("good (?:morning|afternoon|evening)|hello|hi(?: there)?|hey(?: there)?|how are you|what's up", phrase) { return mac(.say("Hi! What should I do?")) }
        if fits("good night|goodbye|bye|see you(?: later)?", phrase) { return mac(.say("See you")) }
        return nil
    }

    // MARK: Windows, tabs and pages

    private static func window(_ phrase: String) -> QuickRequest? {
        let this = "(?:this|the|it|that|my|this whole|the whole)(?: page| tab| website| site| document| file)?"
        if fits("(?:open |start |make )?(?:a |an )?(?:new )?(?:private|incognito)(?: new)? (?:window|tab|mode|browser)|go incognito", phrase) { return inBrowser("n", [.command, .shift]) }
        if fits("(?:re-?open|bring back|get back|restore)(?: the| my)?(?: last)?(?: closed)? tab(?: (?:i|you) just closed| i closed)?|open the (?:last )?closed tab(?: again)?|open the tab i (?:just )?closed", phrase) { return inBrowser("t", [.command, .shift]) }
        if fits("(?:open|make|start) (?:a |another )?(?:new )?(?:browser )?window", phrase) { return keys("n", [.command]) }
        if fits("close (?:this|the|my|that)(?: current)? (?:window|tab)|close current tab", phrase) { return keys("w", [.command]) }
        if fits("(?:go to|switch to|show|open)?(?: ?the)? ?next tab|(?:go )?(?:one )?tab (?:to the )?right|switch tabs?", phrase) { return keys("tab", [.control]) }
        if fits("(?:go to|switch to|go back to|show|open)(?: the)? (?:previous|last) tab|(?:go )?(?:one )?tab (?:to the )?left", phrase) { return keys("tab", [.control, .shift]) }
        let order = ["first": "1", "second": "2", "third": "3", "fourth": "4", "fifth": "5", "1": "1", "2": "2", "3": "3", "4": "4", "5": "5", "6": "6", "7": "7", "8": "8", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5"]
        if let place = (match("(?:go to|switch to|show|open) (?:the )?(\\w+) tab", phrase) ?? match("(?:go to|switch to|show|open) tab (?:number )?(\\w+)", phrase)).flatMap({ order[$0[0]] }) { return keys(place, [.command]) }
        if fits("(?:open|show|see)(?: me)?(?: my| the| browser)? (?:browsing |browser )?history", phrase) { return inBrowser("y", [.command]) }
        if fits("(?:open|show|see)(?: me)?(?: my| the)? bookmarks", phrase) { return inBrowser("b", [.command, .option]) }
        if fits("open (?:the )?preferences", phrase) { return keys(",", [.command]) }
        if fits("copy (?:the |this )?(?:page )?(?:link|url|address)(?: (?:of|to|for) (?:this|the) (?:page|site|website|tab))?", phrase) { return .init(commands: [.press(.init("l", [.command])), .press(.init("c", [.command]))], isWhole: true) }
        if fits("(?:go to (?:the )?)?next(?: page)?", phrase) { return .init(command: .click("next"), isWhole: true) }
        if fits("previous", phrase) { return .init(command: .click("previous"), isWhole: true) }
        if fits("close (?:all|all of)(?: my| the| these)? tabs|close every tab", phrase) { return inBrowser("w", [.command, .shift]) }
        if fits("close (?:all|all of)(?: my| the| these)? windows|close every window", phrase) { return keys("w", [.command, .option]) }
        if fits("send|submit", phrase) { return .init(command: .click(phrase), isWhole: true) }
        if fits("bookmark(?: \(this))?|(?:add|save) \(this) (?:to|as)(?: my| a)? (?:bookmarks?|favorites?)", phrase) { return keys("d", [.command]) }
        if fits("save \(this)", phrase) { return keys("s", [.command]) }
        if fits("print(?: \(this)| out \(this))?", phrase) { return keys("p", [.command]) }
        if fits("refresh \(this)|reload \(this)", phrase) { return keys("r", [.command]) }
        if fits("(?:undo|redo) \(this)", phrase), phrase.hasPrefix("redo") { return keys("z", [.command, .shift]) }
        if fits("copy (?:this|that|it)", phrase) { return keys("c", [.command]) }
        if fits("cut(?: this| that| it)?", phrase) { return keys("x", [.command]) }
        if fits("paste(?: it| that| this)?(?: here| in here| in)?", phrase) { return keys("v", [.command]) }
        if fits("select (?:everything|it all|all of (?:it|this)|all text|all the text)", phrase) { return keys("a", [.command]) }
        if fits("(?:new|next) line|(?:press|hit) (?:the )?(?:return|enter)(?: key)?", phrase) { return keys("return") }
        if fits("(?:make|zoom)(?: in)?(?: on)? (?:the |this |it )?(?:text |page |letters |font |everything )?(?:bigger|larger)|zoom in(?: on (?:this|that|it))?|enlarge (?:this|it|the text)|i can't (?:read|see) (?:this|it)", phrase) { return keys("=", [.command]) }
        if fits("make (?:the |this |it )?(?:text |page |letters |font |everything )?smaller|zoom out(?: of (?:this|it))?", phrase) { return keys("-", [.command]) }
        if fits("(?:go|get) out of full ?screen|(?:exit|leave|close|stop) full ?screen|(?:go|enter) (?:to |into )?(?:real )?full ?screen", phrase) { return phrase.hasPrefix("go f") || phrase.hasPrefix("go to") || phrase.hasPrefix("enter") ? .init(command: .placeWindow(.full), isWhole: true) : keys("f", [.command, .control]) }
        if fits("open spotlight|(?:open )?spotlight(?: search)?", phrase) { return keys("space", [.command]) }
        if fits("switch (?:the )?apps?|(?:go|switch)(?: back)? to (?:the )?(?:last|previous|other) app", phrase) { return keys("tab", [.command]) }
        if fits("go back(?: (?:one|a) page| to (?:the )?(?:previous|last) page)|go to (?:the )?(?:previous|last) page|(?:the )?(?:previous|last) page|back", phrase) { return keys("[", [.command]) }
        if let word = (match("(?:find|look for|search for|search)(?: the)?(?: words?)? (.+) (?:on|in) (?:this|the) (?:page|document|article|website|site)", phrase) ?? match("search (?:this|the) (?:page|document|article|website|site) for (.+)", phrase))?[0], word.count < 60 {
            return .init(commands: [.press(.init("f", [.command])), .type(word), .press(.init("return"))], isWhole: true)
        }
        return scrolling(phrase) ?? arranging(phrase)
    }

    private static func scrolling(_ phrase: String) -> QuickRequest? {
        func go(_ direction: Direction, _ amount: ScrollAmount) -> QuickRequest { .init(command: .scroll(direction, amount), isWhole: true) }
        if let way = match("(?:scroll|go|move)(?: a (?:bit|little))? (down|up)(?: a)? (?:bit|little|little bit|tiny bit|slightly)", phrase)?[0] ?? match("(?:scroll|go) a (?:bit|little) (?:further |more )?(down|up)", phrase)?[0] { return go(way == "up" ? .up : .down, .small) }
        if fits("(?:scroll|go|jump)(?: all the way)?(?: back)?(?: up)? to the (?:very )?(?:top|start|beginning)(?: of .+)?|scroll all the way up|back to (?:the )?top", phrase) { return go(.up, .end) }
        if fits("(?:scroll|go|jump)(?: all the way)?(?: down)? to the (?:very )?(?:bottom|end)(?: of .+)?|scroll all the way down", phrase) { return go(.down, .end) }
        if fits("(?:scroll|go|keep going|keep scrolling|scroll further|go further|move)(?: down)(?: more| again| further| please| the page)?|scroll(?: more| again)?|(?:further|more) down|down|show me more|keep going", phrase) { return go(.down, .page) }
        if fits("(?:scroll|go|keep going|keep scrolling|move|scroll back|go back)(?: up)(?: more| again| further| the page)?|(?:further|more) up|up", phrase) { return go(.up, .page) }
        return nil
    }

    private static func arranging(_ phrase: String) -> QuickRequest? {
        if let side = match("(?:put|move|snap) (?:this|the|my)?(?: ?window)?(?: to| on)?(?: the)? (left|right)(?: side| half)?(?: of (?:the |my )?screen)?", phrase)?[0] { return .init(command: .placeWindow(side == "left" ? .left : .right), isWhole: true) }
        return nil
    }

    // MARK: Sound and video

    static func playing(_ phrase: String) -> QuickRequest? {
        let what = "(?:the |this |my |it|that)?(?:music|song|video|youtube|spotify|movie|show|podcast|sound|playback|audio)?"
        if fits("(?:pause|unpause|un-pause|resume|continue|stop|stop playing|turn off|shut off)(?: playing)? \(what)", phrase) || fits("start (?:the |this |my )?(?:music|song|video|podcast)", phrase), !["stop it", "stop that", "turn off it", "turn off that", "turn off sound", "continue it", "turn off the sound"].contains(phrase), phrase.contains(" ") { return .init(command: .media(.playPause), isWhole: true) }
        if fits("unpause|keep playing|play it(?: again)?|play the (?:music|video|song)|hit play|press play", phrase) { return .init(command: .media(.playPause), isWhole: true) }
        if fits("(?:play|skip to|go to)(?: the)? next (?:song|track|one)|next (?:track|one)|skip (?:it|this|this one|the song|that one)", phrase) { return .init(command: .media(.next), isWhole: true) }
        if fits("(?:play|go to|go back to)(?: the)? (?:previous|last) (?:song|track)|previous track", phrase) { return .init(command: .media(.previous), isWhole: true) }
        if fits("(?:play|skip to|go to)(?: the)? next video|next video|skip (?:this |the )?video", phrase) { return keys("n", [.shift]) }
        if fits("(?:skip|go|jump|move|fast)[- ]?(?:ahead|forward)(?: (?:a (?:bit|little)|\\d+ seconds?|ten seconds))?", phrase) { return .init(commands: [.press(.init("right")), .press(.init("right"))], isWhole: true) }
        if fits("rewind(?: (?:it|a (?:bit|little)|\\d+ seconds?|ten seconds))?|(?:skip|go|jump) back (?:a (?:bit|little)|\\d+ seconds?|ten seconds)", phrase) { return .init(commands: [.press(.init("left")), .press(.init("left"))], isWhole: true) }
        if fits("(?:make |put )?(?:the |this )?video(?: in| to)? (?:full ?screen|bigger)|full ?screen (?:the |this )?video", phrase) { return keys("f") }
        if fits("(?:turn on|turn off|show|hide|put on)(?: the)? (?:captions|subtitles)", phrase) { return keys("c") }
        if fits("(?:press|click|hit)(?: the)? (?:play|pause)(?: button)?", phrase) { return .init(command: .media(.playPause), isWhole: true) }
        if fits("like (?:this|the|it)(?: video| post| one)?", phrase) { return .init(command: .click("like"), isWhole: true) }
        if fits("subscribe(?: to (?:this|the|it)(?: channel)?)?", phrase) { return .init(command: .click("Subscribe"), isWhole: true) }
        if let wanted = match("watch (?:me )?(?:the |a |an |some )?(.+(?:trailer|highlights|interview|clip|clips|videos?|review|tutorial|documentary|concert|news|live ?stream))", phrase)?[0] ?? match("play (?:me )?(?:some |a )?(.+ videos?)", phrase)?[0], !points(wanted), result(phrase) == nil, words(wanted).isDisjoint(with: ["next", "last", "previous", "other"]), let site = Site.named("youtube") {
            return site.address(for: wanted).map { .init(commands: wanted.hasSuffix("videos") ? [.openURL($0)] : [.openURL($0), .openResult(1)], isWhole: true) }
        }
        if fits("skip (?:the |this )?(?:ads?|commercials?|advertisement)", phrase) { return .init(command: .click("Skip"), isWhole: true) }
        if fits("(?:start |play |put on )(?:playing )?(?:some |the )?music|i want (?:some )?music|put some music on", phrase) { return play("music", on: Site.named("youtube") ?? Site("", home: "")) }
        if fits("(?:play|open|put on)(?: my)? (?:liked|favorite|favourite|saved) songs", phrase) { return open("https://open.spotify.com/collection/tracks") }
        if fits("(?:play|put on|watch|find|find me)(?: me)? (?:a |some )?(?:movies?|tv shows?|series|something to watch|tv)", phrase) { return open("https://www.netflix.com") }
        return nil
    }

    // MARK: Time and notes

    private static let amounts = ["a": 1, "an": 1, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "forty five": 45, "forty-five": 45, "sixty": 60, "half an": 0]
    private static let longestTimer = 86_400

    static func timing(_ phrase: String, now: Date = .now) -> QuickRequest? {
        let length = "(\\d{1,4}|half an|an?|[a-z]+(?:[- ]five)?)[- ]?(second|minute|hour|sec|min)s?", timer = "(?:set|start|make|create|put on|give me)?(?: me)?(?: an?)?"
        if let parts = match("\(timer) ?timer (?:for|of) \(length)(?: and a half)?", phrase) ?? match("\(timer) ?\(length) timer", phrase) ?? match("timer \(length)", phrase) ?? match("(?:tell|remind|wake|alert) me in \(length)", phrase),
           let count = Int(parts[0]) ?? amounts[parts[0]] {
            let unit = parts[1].hasPrefix("h") ? 3600 : parts[1].hasPrefix("m") ? 60 : 1
            let seconds = parts[0] == "half an" ? unit / 2 : count * unit + (phrase.hasSuffix(" and a half") ? unit / 2 : 0)
            return seconds > 0 && seconds <= longestTimer ? mac(.timer(seconds: seconds)) : nil
        }
        if let half = match("\(timer) ?timer (?:for|of) (?:one|an?) and a half (hour|minute)s?", phrase)?[0] { return mac(.timer(seconds: half == "hour" ? 5400 : 90)) }
        if fits("(?:cancel|stop|turn off|end|delete)(?: the| my| all)? timers?", phrase) { return mac(.stopTimers) }
        if let parts = match("remind me in \(length) (?:to|about|that) (.+)", phrase), let count = Int(parts[0]) ?? amounts[parts[0]] {
            let unit = parts[1].hasPrefix("h") ? 3600 : parts[1].hasPrefix("m") ? 60 : 1
            return mac(.remind(capital(parts[2]), at: now.addingTimeInterval(Double(parts[0] == "half an" ? unit / 2 : count * unit))))
        }
        if let wake = match("(?:set|make|create)(?: me)?(?: an?| the| my)? alarm (.+)", phrase)?[0] ?? match("wake me(?: up)? (.+)", phrase)?[0] { return reminder("Alarm", wake, now) }
        if let wish = match("(?:remind me|set a reminder|create a reminder|make a reminder|add a reminder|don't let me forget)(?: to| about| that| for)? (.+)", phrase)?[0], !["it", "this", "that"].contains(wish) { return reminder(nil, wish, now) }
        if let parts = match("(?:add|put) (.+?) (?:to|on) (?:my |the )?(?:shopping|grocery|groceries|to-?do|to do|reminders?|task)(?: list)?", phrase), !points(parts[0]) { return mac(.remind(capital(parts[0]), at: nil)) }
        return note(phrase)
    }

    private static func reminder(_ name: String?, _ wish: String, _ now: Date) -> QuickRequest? {
        let time = EventTime.read(wish, now: now), form = DateFormatter()
        (form.locale, form.dateFormat) = (Locale(identifier: "en_US_POSIX"), "yyyyMMdd'T'HHmmss")
        guard name == nil || time != nil else { return nil }
        let start = time.flatMap { $0.dates.split(separator: "/").first }.map(String.init) ?? ""
        // "On Friday" without an hour means that morning.
        guard !start.isEmpty, var at = form.date(from: start.contains("T") ? start : start + "T090000") else { return mac(.remind(capital(wish), at: nil)) }
        // "Wake me up at 7" is the morning, and a time that has passed means tomorrow.
        if name != nil, !wish.contains("p"), Calendar.current.component(.hour, from: at) >= 17 { at = at.addingTimeInterval(-43_200) }
        if at <= now { at = at.addingTimeInterval(86_400) }
        let title = cut((time?.title ?? "").lowercased(), "^(?:to|about|that|for) ")
        return mac(.remind(name ?? (title.isEmpty ? "Reminder" : capital(title)), at: at))
    }

    private static func note(_ phrase: String) -> QuickRequest? {
        let new: [Command] = [.openApp("Notes"), .press(.init("n", [.command]))]
        if fits("(?:take|make|start|create|write|open)(?: me)?(?: down)?(?: a)?(?: new| quick)? note|new note", phrase) { return .init(commands: new, isWhole: true) }
        guard let text = match("(?:take|make|create|write|add|leave)(?: me)?(?: down)?(?: a)?(?: new| quick)? note (?:that says|saying|that|called|named|to|about|of) (.+)", phrase)?[0] ?? match("(?:write|note|jot) down(?: that)? (.+)", phrase)?[0], !["it", "this", "that"].contains(text) else { return nil }
        return .init(commands: new + [.type(capital(text))], isWhole: true)
    }

    // MARK: Finding things

    private static let assistants: [(names: String, address: String)] = [("chat ?gpt|chat g p t", "https://chatgpt.com/?q="), ("claude", "https://claude.ai/new?q="), ("perplexity", "https://www.perplexity.ai/search?q="), ("google|the internet|the web", "https://www.google.com/search?q=")]

    static func finding(_ phrase: String) -> QuickRequest? {
        for (names, address) in assistants {
            if let asked = match("ask (?:\(names))(?: about| to| for)? (.+)", phrase) ?? match("(?:open|go to) (?:\(names)) and (?:ask(?: it)?(?: about| to| for)?|search(?: for)?|tell it to) (.+)", phrase) { return open(address + Site.encoded(asked[0])) }
        }
        if let file = match("(?:find|look for|search for|open)(?: me)?(?: a| the| my)? (?:files?|documents?|pdf|folder) (?:called|named|about|with the name) (.+)", phrase)?[0] ?? match("search (?:my |the |this )?(?:mac|computer|laptop|files|documents) for (?:a |the |my )?(.+)", phrase)?[0]
            ?? match("find my (.+ (?:documents?|files?|pdfs?|folder|resume|cv|photos?|spreadsheets?|presentations?|contracts?|invoices?))", phrase)?[0] ?? match("(?:find|open) my (resume|cv|cover letter)", phrase)?[0] {
            return .init(commands: [.press(.init("space", [.command])), .type(file)], isWhole: true)
        }
        if let picture = match("(?:show me|find|find me|search for|look for|get me|look up)(?: a| an| some| the)? (?:pictures?|images?|photos?|pics?) of (.+)", phrase)?[0] { return open("https://www.google.com/search?udm=2&q=" + Site.encoded(picture)) }
        if let subject = match("(?:open|find|show me|go to|read)?(?: ?the| ?a)? ?wikipedia (?:page|article|entry)s? (?:about|on|for|of) (.+)", phrase)?[0] { return Site.named("wikipedia")?.address(for: subject).map(open) }
        if let place = match("(?:find|find me|look for|search for|show me|i need|i want)(?: an?)?(?: cheap| nice| good)? airbnbs?(?: in| near| at) (.+)", phrase)?[0], !points(place) { return Site.named("airbnb")?.address(for: place).map(open) }
        if let parts = match("(?:find|find me|look for|search for|show me|are there any)(?: an?| some| the)? ?(.*?) ?(?:jobs?|work|positions?) (?:in|near|around) (.+)", phrase) { return open("https://www.indeed.com/jobs?q=\(Site.encoded(parts[0]))&l=\(Site.encoded(parts[1]))") }
        if let parts = match("(?:find|find me|look for|search for|show me)(?: an?| some| the)?(?: cheap| nice)? ?(apartments?|houses?|homes?|condos?)(?: (for rent|for sale|to rent|to buy))? (?:in|near|around) (.+)", phrase) {
            let place = Site.encoded(parts[2]), rents = parts[1].hasSuffix("rent") || (parts[1].isEmpty && parts[0].hasPrefix("apart"))
            return open("https://www.zillow.com/homes/\(rents ? "for_rent" : "for_sale")/\(place)_rb/")
        }
        return eatingAndShopping(phrase) ?? posting(phrase)
    }

    private static func eatingAndShopping(_ phrase: String) -> QuickRequest? {
        if fits("how(?:'s| is)(?: the)? traffic(?: .+)?|(?:show|check)(?: me)?(?: the)? traffic", phrase) { return open("https://www.google.com/maps/@?api=1&map_action=map&layer=traffic") }
        if let show = match("(?:get|find|buy|search for|look for)(?: me)?(?: some)? (?:concert |show )?tickets (?:for|to) (.+)", phrase)?[0], !points(show), match("(?:london|paris|new york|rome|miami|.* by (?:train|plane|bus))", show) == nil { return Site.named("ticketmaster")?.address(for: show).map(open) }
        if let place = match("(?:book|reserve|get)(?: me)? a table(?: for \\w+)? at (.+?)(?: (?:tonight|tomorrow|on|at|for)\\b.*)?", phrase)?[0], !points(place) { return Site.named("opentable")?.address(for: place).map { .init(command: .openURL($0), isWhole: false) } }
        if let dish = match("(?:show me|find|find me|get me|look up|search for|give me)(?: an?| some| the)? ?((?:[a-z]+ ){1,4}recipes?)", phrase)?[0], !points(dish) { return .init(command: .searchWeb(dish), isWhole: true) }
        let places = "restaurants?|cafes?|coffee shops?|coffee|sushi|pizza|burgers?|bars?|gyms?|pharmac(?:y|ies)|gas stations?|supermarkets?|grocery stores?|hospitals?|parking|atms?|banks?|dentists?|doctors?|barbers?|hair salons?|bakery|bakeries|plumbers?|electricians?|mechanics?|vets?|lawyers?|parks|food|places? to eat|(?:sushi|pizza|lunch|dinner|breakfast|brunch|burger|coffee|taco) places?"
        if let found = match("(?:find|find me|show me|look for|search for|where is|where's|where are|i need|are there any)(?: an?| some| the| any)? ?((?:[a-z]+ )?(?:\(places)))(?: nearby| close by| around here| near here| closest to me| around me)?", phrase)?[0] {
            return open("https://www.google.com/maps/search/" + Site.encoded(cut(found, "^(?:nearest|closest) ") + " near me"))
        }
        if fits("(?:order|get|i want)(?: me)?(?: some| a)? (?:food|takeout|take-?away|dinner|lunch|breakfast)(?: delivered| delivery)?", phrase) { return open("https://www.doordash.com") }
        if let food = match("(?:order|get|i want)(?: me)?(?: some| an?)? ((?:[a-z]+ )?(?:pizza|burgers?|sushi|tacos?|burritos?|chinese food|thai food|indian food|mexican food|chicken|ramen|pasta|sandwich|salad))(?: delivered| delivery)?", phrase)?[0] { return Site.named("doordash")?.address(for: food).map(open) }
        if fits("(?:order|get|call|book)(?: me)? (?:an? )?(?:uber|taxi|cab|ride)", phrase) { return open("https://m.uber.com") }
        if fits("(?:track|where is|where's|find|check|check on)(?: my)?(?: the)? (?:package|packages|order|orders|parcel|delivery|deliveries|amazon package|amazon order)", phrase) { return open("https://www.amazon.com/gp/css/order-history") }
        if let item = match("(?:buy|order|re-?order|shop for|i want to buy|i need to buy)(?: me)?(?: some| an?| more| new)? (.+)", phrase)?[0], !points(item), match(".*\\b(?:on|from|at|and|for|the)\\b.*", item) == nil, item.split(separator: " ").count <= 5 { return Site.named("amazon")?.address(for: item).map(open) }
        if fits("add (?:this|it|that|this one)?(?: ?to)?(?: my| the)? ?(?:cart|basket|bag)", phrase) { return .init(command: .click("add to cart"), isWhole: true) }
        return nil
    }

    /// Opens the right app at once. Who it is can only be seen there, so the AI goes on from it.
    static func reaching(_ phrase: String) -> QuickRequest? {
        if fits("(?:text|message|imessage) (?!on |to |in )(?:.+)|send (?:a |an )?(?:text|message|imessage)(?: message)? to .+", phrase), match(".* (?:on|in) (.+)", phrase).flatMap({ Site.named($0[0]) }) == nil, !["this", "it", "that"].contains(String(phrase.split(separator: " ").last ?? "")) {
            return .init(command: .openApp("Messages"), isWhole: false)
        }
        if fits("(?:call|facetime|video call|phone) (?!it|this|that)(?:.+)", phrase) { return .init(command: .openApp("FaceTime"), isWhole: false) }
        if fits("(?:reply to|answer) (?:the |my )?(?:last|latest|newest) (?:e-?mail|mail)", phrase) { return .init(command: .openURL(inbox), isWhole: false) }
        if fits("(?:open|show me|find)(?: my| the)? (?:last|latest|most recent|recent) (?:google )?(?:docs?|documents?|sheets?|files?)", phrase) { return open("https://drive.google.com/drive/recent") }
        return nil
    }

    private static func posting(_ phrase: String) -> QuickRequest? {
        if let text = match("(?:post a tweet|write a tweet|send a tweet|tweet)(?: saying| that says| that)? (.+)", phrase)?[0], !["this", "it", "that"].contains(text) { return open("https://x.com/intent/post?text=" + Site.encoded(capital(text))) }
        if fits("(?:post|write|send|make|create)(?: a)?(?: new)? (?:tweet|post on (?:twitter|x))|post on (?:twitter|x)|tweet", phrase) { return open("https://x.com/intent/post") }
        if let site = match("(?:make a |write a |create a )?post (?:something )?(?:on|to) (.+)", phrase).flatMap({ Site.named($0[0]) }) { return .init(command: .openURL(site.home), isWhole: true) }
        if fits("(?:what's|what is)(?: trending| happening)(?: on| in)? (?:twitter|x)|(?:show me )?(?:twitter )?trends|trending on (?:twitter|x)", phrase) { return open("https://x.com/explore") }
        if fits("(?:read|tell|give|show)(?: me)?(?: the)? (?:latest )?(?:news|headlines)|(?:what's|what is) (?:in |on )?the news|what's (?:happening|going on) in the world", phrase) { return open("https://news.google.com") }
        if fits("(?:what's|what is|when's|when is|show me|open) (?:my )?next (?:meeting|event|appointment|call)|(?:do i have )?any meetings today|do i have (?:any )?meetings(?: today)?", phrase) { return open("https://calendar.google.com/calendar/u/0/r/day") }
        if fits("(?:take me to |go to |show me )?my (?:e-?mails?|mail|inbox)", phrase) { return open(inbox) }
        if fits("(?:take me to |go to )?my calendar", phrase) { return open("https://calendar.google.com") }
        if fits("open (?:the |my )?(?:last )?(?:file|thing|document) (?:i|that i) (?:just )?downloaded|(?:open|show)(?: me)?(?: my| the)? (?:latest|last|recent) downloads?", phrase) { return MacPlaces.address("downloads").map(open) }
        if fits("(?:change|set|pick)(?: my| the)? (?:wallpaper|background)", phrase) { return MacPlaces.address("wallpaper settings").map(open) }
        if fits("(?:open|show)(?: me)?(?: my| the)? camera roll", phrase) { return .init(command: .openApp("Photos"), isWhole: true) }
        if let site = match("(?:log|sign) me in ?to (?:my )?(.+?)(?: account)?", phrase).flatMap({ Site.named($0[0]) }) { return open(site.home) }
        if let list = match("(?:make|create|start|write)(?: me)?(?: an?| my)?(?: new)? ((?:[a-z-]+ ){0,2}list)(?: of (.+))?", phrase), !["wish list", "play list"].contains(list[0]) {
            return .init(commands: [.openApp("Notes"), .press(.init("n", [.command])), .type(capital(list[1].isEmpty ? list[0] : list[1]) + "\n")], isWhole: true)
        }
        if fits("join (?:a |the |my )?zoom(?: call| meeting)?", phrase) { return open("https://zoom.us/join") }
        if fits("(?:do i have|are there|check for)(?: any)?(?: new| unread)? (?:messages|texts)|(?:show|check|read|open)(?: me)?(?: my)?(?: new| unread)? (?:texts?|text messages)", phrase) { return .init(command: .openApp("Messages"), isWhole: true) }
        if fits("(?:show me|see|look at|open|view)(?: my)? (?:photos|pictures)", phrase) { return .init(command: .openApp("Photos"), isWhole: true) }
        return nil
    }

    /// "Put Chrome on the left and Notes on the right". The names are looked up by the parser.
    static func sideBySide(_ phrase: String) -> (left: String, right: String)? {
        guard let parts = match("(?:put|open|show|have) (.+?) (?:on|to) the (left|right)(?: side)?(?:,)? and (.+?) (?:on|to) the (left|right)(?: side)?", phrase), parts[1] != parts[3] else {
            return match("(?:put|open|show) (.+?) and (.+?) (?:side by side|next to each other)", phrase).map { ($0[0], $0[1]) }
        }
        return parts[1] == "left" ? (parts[0], parts[2]) : (parts[2], parts[0])
    }

    // MARK: Anything else worth a search

    private static let screenWords: Set<String> = ["button", "link", "checkout", "settings", "setting", "option", "options", "popup", "login", "section", "word", "price", "file", "files", "document", "documents", "photo", "photos", "email", "emails", "message", "messages", "review", "reviews", "captcha", "form", "field", "result", "results"]

    /// What the AI would only have searched for anyway.
    static func plainSearch(_ phrase: String) -> QuickRequest? {
        if fits("(?:what's |what is )?(?:\\$|€|£)?\\d[\\d.,]* ?(?:plus|minus|times|divided by|percent of|[-+*/x%]) ?\\d[\\d.,]*(?: .*)?|(?:\\$|€|£)?\\d[\\d.,]* [a-z]+ (?:in|to) [a-z]+", phrase) { return .init(command: .searchWeb(phrase), isWhole: true) }
        if fits("what(?:'s| is) my ip(?: address)?", phrase) { return .init(command: .searchWeb("what is my ip"), isWhole: true) }
        if let list = hotelsOrFlights(phrase) { return list }
        if let asked = match("(?:who|who's|when|when's|where|where's|which|why|how|is there|is it|will it|did|does|can (?:i|you|dogs|cats|people)|are|was|were|has|should i) .+", phrase).map({ _ in phrase }) ?? match("what (?:year|kind|type|color|country|movie|song|happened|happens|causes|does|do|did|was|were|are|is|should|time does|time do) .+", phrase).map({ _ in phrase }),
           !points(asked), !isAboutScreen(asked), asked.split(separator: " ").count >= 3, match(".*" + nextStep, asked) == nil { return .init(command: .searchWeb(asked), isWhole: true) }
        if fits("(?:is it|will it|is it going to|do i need|should i bring|how) .*\\b(?:rain|raining|snow|snowing|cold|hot|warm|sunny|windy|umbrella|jacket)\\b.*", phrase) { return .init(command: .searchWeb("weather"), isWhole: true) }
        guard let subject = match("(?:search(?! for)|find me|find|look for|get me) (.+)", phrase)?[0] ?? match("tell me (a joke|a fun fact|about .+)", phrase)?[0], !subject.hasPrefix("the "), !points(subject), !isAboutScreen(subject),
              match(".*" + nextStep, subject) == nil, subject.split(separator: " ").count <= 8, match(".*\\b(?:hotels?|flights?|ticket|tickets|cheaper|for me to|nearby|book|reserve)\\b.*", subject) == nil else { return nil }
        return .init(command: .searchWeb(phrase.hasPrefix("tell me a ") ? String(subject.dropFirst(2)) : withoutArticle(subject)), isWhole: true)
    }

    /// "Hotels in Miami" without a verb.
    private static func hotelsOrFlights(_ phrase: String) -> QuickRequest? {
        guard match("(?:cheap |cheapest |best )?(?:hotels?|flights?) (?:in|to|from) .+", phrase) != nil else { return nil }
        return read("find me " + phrase)
    }

    static func isAboutScreen(_ text: String) -> Bool { !words(text).isDisjoint(with: screenWords) }
}
