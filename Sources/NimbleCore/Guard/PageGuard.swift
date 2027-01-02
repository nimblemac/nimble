import Foundation

/// Nimble's own last look before the AI presses something that matters. It never depends on the AI noticing.
public struct PageGuard: Sendable {
    public struct Control: Equatable, Sendable {
        let role: String, label: String, near: String, value: String, isPrivate: Bool, isEmpty: Bool
        /// Private contents are never passed in, only whether there are any.
        public init(role: String, label: String, near: String = "", value: String = "", isPrivate: Bool = false, isEmpty: Bool = false) {
            self.role = role; self.label = label; self.near = near; self.value = value; self.isPrivate = isPrivate; self.isEmpty = isEmpty
        }
    }

    public enum Ruling: Equatable, Sendable {
        case go
        /// Press this control on the page instead.
        case instead(Int)
        /// The AI can put it right. The second text is for the person, in case it can't.
        case fix(String, person: String)
        /// Only the person can go on.
        case person(String)
    }

    private let controls: [Control]
    private let texts: [String]
    private let request: String
    private let saidDates: [DayMonth]

    public init(controls: [Control], texts: [String], request: String, saidDates: [DayMonth]) {
        self.controls = controls
        self.texts = texts
        self.request = request
        self.saidDates = saidDates
    }

    /// Whether a button needs this look at all, so ordinary clicks stay instant.
    public static func isWatched(_ name: String) -> Bool { signsIn(name) || commits(name) || acceptsCookies(name) }

    /// The place says which control it is, because a page can have two with the same name.
    public func clicking(_ name: String, at place: Int? = nil) -> Ruling {
        let place = place ?? controls.firstIndex { $0.label == name }
        if Self.acceptsCookies(name), let place, isCookieBanner(name, place), !wantsCookies { return cookieRuling(place) }
        let isLink = place.map { controls[$0].role == "AXLink" } ?? false
        let missing = controls.indices.filter { controls[$0].isPrivate && controls[$0].isEmpty && belongs($0, to: place) }.map { controls[$0] }
        if Self.signsIn(name), !isLink, missing.contains(where: { !Self.isCard($0) }) { return .person(Self.passwordNote) }
        guard Self.commits(name) else { return .go }
        if !missing.isEmpty, !Self.paysElsewhere(name), !isLink || Self.pays(name) {
            return .person(missing.contains(where: Self.isCard) ? Self.cardNote : Self.privateNote)
        }
        return dateRuling
    }

    /// Return in a text box presses the form's own button, so that button is what counts.
    public func submitting(from place: Int) -> Ruling {
        guard let button = owner(of: place) else { return .go }
        return clicking(controls[button].label, at: button)
    }

    // MARK: Forms

    /// A box belongs to the first button after it that sends something. The one in the page's header says nothing about the form below.
    private func belongs(_ box: Int, to button: Int?) -> Bool {
        if controls[box].label.lowercased().contains("optional") { return false }
        guard let button, let owner = owner(of: box) else { return true }
        return owner == button
    }
    private func owner(of box: Int) -> Int? {
        controls.indices.first { index in
            let item = controls[index]
            return index > box && !["AXLink", "AXStaticText"].contains(item.role) && !item.isPrivate && !Self.paysElsewhere(item.label)
                && (Self.signsIn(item.label) || Self.commits(item.label))
        }
    }

    public static let passwordNote = "Type your password and sign in. Then say “continue”."
    public static let cardNote = "Fill in your card and pay. Then say “continue”."
    public static let privateNote = "Fill in the private part yourself. Then say “continue”."

    // MARK: Cookies

    private static let accepts: Set<String> = [
        "accept", "accept all", "accept cookies", "accept all cookies", "allow", "allow all", "allow cookies", "allow all cookies", "agree", "i agree", "agree to all",
        "agree and close", "accept and close", "accept and continue", "yes i agree", "acceptera", "acceptera alla", "godkänn", "godkänn alla", "tillåt alla",
        "akzeptieren", "alle akzeptieren", "zustimmen", "allen zustimmen", "accepter", "tout accepter", "accepter et fermer", "aceptar", "aceptar todo", "aceptar todas",
        "accetta", "accetta tutto", "accetta tutti", "accepteren", "alles accepteren", "alle cookies akzeptieren", "acceptera alla cookies", "godkänn alla cookies",
    ]
    private static let rejects = [
        "reject", "decline", "refuse", "deny", "necessary", "essential", "required only", "only essentials", "rejecting", "without accepting", "disagree", "do not accept",
        "avvisa", "neka", "nödvändiga", "ablehnen", "notwendige", "erforderliche", "refuser", "tout refuser", "sans accepter", "rechazar", "necesarias", "rifiuta", "necessari", "weigeren", "noodzakelijke",
    ]
    private static let choices = ["manage", "settings", "preferences", "options", "customize", "customise", "choices", "inställningar", "anpassa", "einstellungen", "paramétrer", "configurar", "personalizza", "instellingen"]
    private static let cookieWords = ["cookie", "kakor", "we value your privacy"]

    /// These also answer invitations and questions, so they need more proof.
    private static let vague: Set<String> = ["accept", "allow", "agree", "i agree", "acceptera", "godkänn", "akzeptieren", "zustimmen", "accepter", "aceptar", "accetta", "accepteren"]
    private static let bannerLength = 3, reach = 6

    private static func acceptsCookies(_ name: String) -> Bool { accepts.contains(plain(name)) }
    /// A "Cookie policy" link at the bottom of a page isn't a banner. A sentence about cookies is.
    private func isCookieBanner(_ name: String, _ place: Int) -> Bool {
        let hasBanner = (texts + [name]).contains { text in
            Self.cookieWords.contains(where: text.lowercased().contains) && (text == name || Self.words(text).count >= Self.bannerLength)
        }
        guard hasBanner, Self.vague.contains(Self.plain(name)) else { return hasBanner }
        // When another button clearly accepts cookies, this one is about something else.
        return !controls.indices.contains { $0 != place && Self.acceptsCookies(controls[$0].label) }
    }
    /// The person may really want them.
    private var wantsCookies: Bool {
        let words = Set(Self.words(request))
        return !words.isDisjoint(with: ["accept", "allow", "agree", "acceptera", "godkänn", "tillåt"])
    }
    private func cookieRuling(_ place: Int) -> Ruling {
        func nearest(_ names: [String]) -> Int? {
            let found = controls.indices.filter { index in
                let label = " \(Self.plain(controls[index].label)) "
                return index != place && abs(index - place) <= Self.reach && controls[index].role != "AXStaticText" && names.contains { label.contains(" \($0) ") }
            }
            // "Reject all" goes with "Accept all". A lone "Decline" may answer something else, so it only counts when there is nothing clearer.
            let clear = found.filter { Self.words(controls[$0].label).count > 1 }
            return (clear.isEmpty ? found : clear).min { abs($0 - place) < abs($1 - place) }
        }
        if let reject = nearest(Self.rejects) { return .instead(reject) }
        guard let more = nearest(Self.choices) else { return .go }
        return .fix("Don't accept cookies. Open “\(controls[more].label)” and allow only the necessary ones.", person: "Pick your cookie choices. Then say “continue”.")
    }

    // MARK: Signing in and paying

    private static let signIns: Set<String> = [
        "sign in", "log in", "login", "log on", "sign on", "continue", "next", "submit", "unlock", "sign up", "register", "create account", "logga in", "fortsätt", "nästa", "skapa konto",
        "anmelden", "einloggen", "weiter", "se connecter", "connexion", "continuer", "iniciar sesión", "entrar", "continuar", "accedi", "continua", "inloggen", "doorgaan",
    ]
    private static func signsIn(_ name: String) -> Bool { signIns.contains(plain(name)) }

    private static func pays(_ name: String) -> Bool { !Set(words(name)).isDisjoint(with: RiskWords.pay) }
    private static func commits(_ name: String) -> Bool {
        let words = Set(words(name))
        return words.isDisjoint(with: RiskWords.browsing) && !words.isDisjoint(with: RiskWords.pay.union(RiskWords.book).union(RiskWords.finish))
    }
    /// These ask for the details on their own page.
    private static func paysElsewhere(_ name: String) -> Bool {
        ["paypal", "apple pay", "google pay", "klarna", "swish"].contains(where: name.lowercased().contains)
    }
    private static func isCard(_ item: Control) -> Bool {
        let name = "\(item.label) \(item.near)".lowercased()
        return ["card", "cvc", "cvv", "security code", "expiry", "expiration", "iban", "kort", "säkerhetskod"].contains(where: name.contains)
    }

    // MARK: Dates

    private var dateRuling: Ruling {
        guard !saidDates.isEmpty else { return .go }
        let shown = (texts + controls.flatMap { [$0.label, $0.near, $0.value] }).reduce(into: Set<DayMonth>()) { $0.formUnion(DayMonth.shown(in: $1)) }
        let missing = saidDates.filter { !shown.contains($0) }.map(\.text)
        guard !shown.isEmpty, !missing.isEmpty else { return .go } // A page without any dates can't be compared. The person still says yes first.
        let days = missing.joined(separator: " and ")
        return .fix("Not booked. The person said \(saidDates.map(\.text).joined(separator: " and ")), but this page doesn't show \(days). Change the dates first.",
                    person: "I can’t see \(days) on this page. Check the dates, then say “continue”.")
    }

    private static func words(_ text: String) -> [String] { text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init) }
    private static func plain(_ text: String) -> String { words(text).joined(separator: " ") }
}
