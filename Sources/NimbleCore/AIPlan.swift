import Foundation

/// The only things the AI may ask for. Anything else is rejected.
public struct AIPlan: Equatable, Sendable {
    public struct Invalid: Error, Equatable { public let reason: String }

    public let say: String
    /// One plain sentence for the person: what it sees, or what is in the way.
    public let why: String
    public let commands: [Command]
    public let isDone: Bool
    /// It cannot go on until the person does or answers something.
    public let needsPerson: Bool
    public let wantsPicture: Bool

    private struct Reply: Decodable { let say: String; let why: String?; let done: Bool; let needs_you: Bool?; let look: Bool?; let actions: [Action] }
    private struct Action: Decodable {
        let `do`: String
        let text: String?
        let id: Int?
        let x: Int?, y: Int?, x2: Int?, y2: Int?
        let modifiers: [Modifier]?
    }

    public static func decode(_ reply: String) throws -> AIPlan {
        guard let start = reply.firstIndex(of: "{"), let end = reply.lastIndex(of: "}"), start < end else {
            throw Invalid(reason: "no plan in reply")
        }
        do {
            let parsed = try JSONDecoder().decode(Reply.self, from: Data(reply[start...end].utf8))
            return AIPlan(say: parsed.say, why: parsed.why ?? "", commands: try parsed.actions.map(command), isDone: parsed.done, needsPerson: parsed.needs_you ?? false,
                          wantsPicture: parsed.look ?? false)
        } catch let error as Invalid {
            throw error
        } catch {
            throw Invalid(reason: "unreadable plan")
        }
    }

    private static func spot(_ x: Int?, _ y: Int?) -> Spot? {
        guard let x, let y, (0...1000).contains(x), (0...1000).contains(y) else { return nil }
        return Spot(x, y)
    }

    private static func command(_ action: Action) throws -> Command {
        let text = action.text ?? ""
        switch action.do {
        case "click": if let id = action.id { return .clickNumber(id, text) }
        case "fill": if let id = action.id { return .fill(id, text) }
        case "choose": if let id = action.id, !text.isEmpty { return .choose(id, text) }
        case "click_at": if let spot = spot(action.x, action.y) { return .clickAt(spot.x, spot.y, text) }
        case "drag":
            if let from = spot(action.x, action.y), let to = spot(action.x2, action.y2) { return .drag(from: from, to: to, text) }
        case "wait": return .wait
        case "open_app" where !text.isEmpty: return .openApp(text)
        case "open_url" where text.hasPrefix("https://") || text.hasPrefix("http://"): return .openURL(text)
        case "open_url": if let address = WebAddress.read(text) { return .openURL(address) }
        case "search_web" where !text.isEmpty: return .searchWeb(text)
        case "type" where !text.isEmpty: return .type(text)
        case "press" where !text.isEmpty: return .press(KeyCombo(text.lowercased(), Set(action.modifiers ?? [])))
        case "scroll": if let direction = Direction(rawValue: text) { return .scroll(direction, .page) }
        default: break
        }
        throw Invalid(reason: "unsupported action \(action.do)")
    }
}
