/// Button names and spoken words the safety rules look for, in the languages Nimble's websites use most.
public enum RiskWords {
    /// Requests where "it probably worked" isn't good enough.
    public static func needsProof(_ request: String) -> Bool {
        let words = Set(request.lowercased().split { !$0.isLetter }.map(String.init))
        return !words.isDisjoint(with: pay.union(book).union(finish).union(send).union(askedToSend).union(askedToDelete))
    }


    static let pay: Set<String> = [
        "buy", "pay", "payment", "purchase", "order", "subscribe", "upgrade", "transfer", "donate",
        "köp", "köpa", "betala", "beställ", "beställa", "överför", "prenumerera", "uppgradera",
        "kaufen", "bezahlen", "zahlen", "bestellen", "überweisen", "abonnieren", "acheter", "payer", "commander", "abonner",
        "comprar", "pagar", "pedir", "suscribirse", "acquista", "acquistare", "paga", "ordina", "kopen", "betalen",
        "encomendar", "køb", "betal", "bestil", "kjøp", "bestill", "osta", "maksa",
    ]
    static let book: Set<String> = [
        "book", "reserve", "boka", "reservera", "buchen", "reservieren", "réserver", "reservar", "prenota", "boeken", "reserveren",
    ]
    static let finish: Set<String> = [
        "complete", "confirm", "slutför", "bekräfta", "confirmer", "confirmar", "conferma", "bevestigen",
    ]
    static let browsing: Set<String> = [
        "by", "sort", "history", "details", "status", "cookies", "cookie", "choices", "preferences", "dates", "guests", "filters",
    ]
    static let send: Set<String> = [
        "send", "post", "publish", "skicka", "publicera", "senden", "absenden", "envoyer", "publier", "enviar", "publicar",
        "invia", "pubblica", "verzenden", "versturen", "lähetä",
    ]
    static let delete: Set<String> = [
        "delete", "erase", "trash", "radera", "löschen", "supprimer", "eliminar", "borrar", "elimina", "verwijderen",
        "excluir", "apagar", "slet", "slett", "poista",
    ]
    static let askedToSend: Set<String> = [
        "send", "message", "text", "email", "mail", "tell", "reply", "respond", "answer", "write", "post", "publish", "tweet", "share",
        "invite", "comment", "skicka", "svara", "skriv", "mejla", "meddela", "säg", "publicera", "dela",
    ]
    static let askedToDelete: Set<String> = [
        "delete", "remove", "erase", "trash", "clear", "empty", "clean", "rid", "radera", "bort", "töm", "rensa", "städa",
    ]
    static let askedToRun: Set<String> = [
        "terminal", "command", "run", "script", "code", "xcode", "shortcut", "type", "kör", "kommando", "skript", "kod",
    ]
    /// Text typed here can run as a command.
    static let commandApps: Set<String> = [
        "com.apple.Terminal", "com.googlecode.iterm2", "dev.warp.Warp-Stable", "com.mitchellh.ghostty", "net.kovidgoyal.kitty",
        "org.alacritty", "io.alacritty", "com.github.wez.wezterm", "co.zeit.hyper", "org.tabby", "com.apple.ScriptEditor2", "com.apple.Automator",
        "com.apple.shortcuts", "com.microsoft.VSCode", "com.todesktop.230313mzl4w4u92", "com.apple.dt.Xcode",
    ]
    static let messagingApps: Set<String> = [
        "com.apple.MobileSMS", "com.apple.mail", "com.tinyspeck.slackmacgap", "net.whatsapp.WhatsApp",
        "com.hnc.Discord", "ru.keepcoder.Telegram", "com.microsoft.teams2", "com.microsoft.Outlook",
    ]
}
