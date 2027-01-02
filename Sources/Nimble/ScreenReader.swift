import AppKit
import ApplicationServices
import NimbleCore

struct ScreenElement {
    let ref: AXUIElement
    let role: String
    let label: String
    let frame: CGRect
    /// Text beside a control that has no name of its own, such as "Adults" beside a plus button.
    var near = ""
    var value = ""
    /// A password or card box. Its contents are never kept, only whether there are any.
    var isPrivate = false
    var isEmpty = false
}

struct ScreenSnapshot {
    var controls: [ScreenElement] = []
    var texts: [String] = []
}

/// Reads controls and text straight from macOS accessibility, so most requests need no screenshot.
enum ScreenReader {
    private static let browsers: Set<String> = [
        "com.google.Chrome", "com.brave.Browser", "com.microsoft.edgemac", "company.thebrowser.Browser",
        "com.vivaldi.Vivaldi", "com.operasoftware.Opera", "com.apple.Safari", "org.mozilla.firefox",
    ]
    private static let actionable: Set<String> = [
        "AXButton", "AXLink", "AXCheckBox", "AXRadioButton", "AXPopUpButton", "AXMenuButton", "AXSlider",
        "AXTextField", "AXTextArea", "AXComboBox", "AXMenuItem", "AXTab", "AXCell", "AXDisclosureTriangle",
    ]
    /// Websites often build buttons from plain boxes and pictures, so these are checked for a click action.
    private static let maybeClickable: Set<String> = ["AXGroup", "AXImage"]
    private static let textRoles: Set<String> = ["AXStaticText", "AXHeading"]
    private static let attributes = [
        kAXRoleAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXPositionAttribute,
        kAXSizeAttribute, kAXChildrenAttribute, kAXPlaceholderValueAttribute, kAXHelpAttribute, kAXValueAttribute,
    ] as CFArray
    private static let timeBudget: Duration = .milliseconds(700)
    private static let pageWait: Duration = .milliseconds(2500)
    private static let maxNodes = 8000
    private static let maxTexts = 60
    private static let rowHeight = 16.0
    private static let rowReach = 280.0
    private static let messagingTimeout: Float = 0.4

    static func window(of app: NSRunningApplication) -> AXUIElement? {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, messagingTimeout)
        // Electron apps and Chromium browsers hide their contents until asked.
        AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        if isBrowser(app) { AXUIElementSetAttributeValue(root, "AXEnhancedUserInterface" as CFString, kCFBooleanTrue) }
        let focused = element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute)
        // Chrome's preview card for a tab counts as a window, and has no page in it.
        guard isBrowser(app), let width = focused.flatMap(frame)?.width, width < smallestBrowser else { return focused }
        let all = element(root, kAXMainWindowAttribute).map { [$0] } ?? []
        return (all + windows(root)).first { (frame(of: $0)?.width ?? 0) >= smallestBrowser } ?? focused
    }

    private static let smallestBrowser = 400.0
    private static func windows(_ root: AXUIElement) -> [AXUIElement] {
        var value: CFTypeRef?
        AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &value)
        return value as? [AXUIElement] ?? []
    }

    static func isBrowser(_ app: NSRunningApplication) -> Bool { app.bundleIdentifier.map(browsers.contains) ?? false }

    /// Browsers take a moment to share a page the first time, so wait for it.
    static func snapshot(of app: NSRunningApplication) async -> ScreenSnapshot {
        guard let window = window(of: app) else { return ScreenSnapshot() }
        guard isBrowser(app) else { return read(from: [window], within: frame(of: window), skippingTabs: false) }
        let deadline = ContinuousClock.now + pageWait
        var page = webPage(in: window)
        while page.map({ children($0).isEmpty }) ?? true, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(60))
            page = webPage(in: window)
        }
        // The page comes first. Other tabs are private and irrelevant, so they are left out.
        return read(from: [page, window].compactMap { $0 }, within: frame(of: window), skippingTabs: true)
    }

    // MARK: Apple menu

    /// "Restart…" is found as "Restart". Only the Apple menu is looked at, and nothing is opened.
    static func appleMenuItem(_ name: String, of app: NSRunningApplication) -> AXUIElement? {
        guard let bar = element(AXUIElementCreateApplication(app.processIdentifier), kAXMenuBarAttribute), let apple = children(bar).first, let menu = children(apple).first else { return nil }
        return children(menu).first { (read($0)[1] as? String ?? "").hasPrefix(name) }
    }

    // MARK: Tabs

    /// The front tab's own button, which stays the same while pages change inside it.
    static func selectedTab(of app: NSRunningApplication) -> AXUIElement? {
        tabs(of: app).first { node in
            var value: CFTypeRef?
            AXUIElementCopyAttributeValue(node, kAXValueAttribute as CFString, &value)
            return (value as? NSNumber)?.boolValue == true
        }
    }

    static func title(of node: AXUIElement) -> String {
        let values = read(node)
        return [1, 2].compactMap { values[$0] as? String }.joined(separator: " ")
    }

    static func tabs(of app: NSRunningApplication) -> [AXUIElement] {
        guard let window = window(of: app) else { return [] }
        var queue = [(node: window, isInTabs: false)], next = 0, found: [AXUIElement] = []
        while next < queue.count, next < 600 {
            let (node, isInTabs) = queue[next], values = read(node), role = values[0] as? String ?? ""
            next += 1
            if role == "AXWebArea" { continue }
            if isInTabs, ["AXRadioButton", "AXTab"].contains(role) { found.append(node); continue }
            let isTabs = isInTabs || role == "AXTabGroup"
            queue.append(contentsOf: (values[5] as? [AXUIElement] ?? []).map { ($0, isTabs) })
        }
        return found
    }

    /// Finds one result by its link alone, top to bottom. Much quicker than reading the whole screen, and it sees below the fold.
    static func result(_ number: Int, on page: URL, in app: NSRunningApplication) -> ScreenElement? {
        guard let root = window(of: app).flatMap(webPage) else { return nil }
        let deadline = ContinuousClock.now + timeBudget
        var stack = [root], visited = 0, links: [AXUIElement] = [], addresses: [URL?] = []
        while let node = stack.popLast(), visited < maxNodes, ContinuousClock.now < deadline {
            let values = read(node)
            visited += 1
            stack.append(contentsOf: (values[5] as? [AXUIElement] ?? []).reversed())
            guard values[0] as? String == "AXLink", let url = address(of: node) else { continue }
            links.append(node)
            addresses.append(url)
            if let index = ResultLinks.position(of: number, among: addresses, on: page) {
                return ScreenElement(ref: links[index], role: "AXLink", label: firstText(read(links[index]), [1, 2, 6, 7]) ?? innerText(links[index]),
                                     frame: frame(of: links[index]) ?? .zero)
            }
        }
        return nil
    }

    struct PageNode { let ref: AXUIElement; let item: GmailPage.Item }

    /// Everything on the page in reading order, also what is scrolled out of sight.
    static func nodes(of app: NSRunningApplication) -> [PageNode] {
        guard let root = window(of: app).flatMap(webPage) else { return [] }
        var stack = [(root, 0)], all: [PageNode] = []
        while let (node, depth) = stack.popLast(), all.count < maxNodes {
            let values = read(node), role = values[0] as? String ?? ""
            let label = firstText(values, role == "AXStaticText" ? [8, 1, 2] : [1, 2, 6, 7, 8]) ?? (["AXHeading", "AXLink", "AXButton"].contains(role) ? innerText(node) : "")
            all.append(.init(ref: node, item: .init(role, label, depth)))
            stack.append(contentsOf: (values[5] as? [AXUIElement] ?? []).reversed().map { ($0, depth + 1) })
        }
        return all
    }

    static func pageAddress(of app: NSRunningApplication) -> URL? { window(of: app).flatMap(webPage).flatMap(address) }

    /// False when the browser doesn't say.
    static func isLoading(_ app: NSRunningApplication) -> Bool {
        guard isBrowser(app) else { return false }
        guard let page = window(of: app).flatMap(webPage), address(of: page) != nil else { return true } // Between two pages.
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(page, "AXLoaded" as CFString, &value) == .success else { return false }
        return (value as? NSNumber)?.boolValue == false
    }

    static func address(of node: AXUIElement) -> URL? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, kAXURLAttribute as CFString, &value) == .success else { return nil }
        return value as? URL
    }

    private static func webPage(in window: AXUIElement) -> AXUIElement? {
        var queue = [window], next = 0
        while next < queue.count, next < 400 {
            let values = read(queue[next])
            if values[0] as? String == "AXWebArea" { return queue[next] }
            queue.append(contentsOf: values[5] as? [AXUIElement] ?? [])
            next += 1
        }
        return nil
    }

    private static func read(from roots: [AXUIElement], within window: CGRect?, skippingTabs: Bool) -> ScreenSnapshot {
        let bounds = window ?? .infinite
        let deadline = ContinuousClock.now + timeBudget
        var result = ScreenSnapshot(), visited = 0, placed: [(text: String, frame: CGRect)] = []
        for (index, root) in roots.enumerated() {
            var queue = [root], next = 0
            while next < queue.count, visited < maxNodes, ContinuousClock.now < deadline {
                let node = queue[next], values = read(node)
                next += 1
                visited += 1
                let role = values[0] as? String ?? ""
                if index > 0, role == "AXWebArea" { continue } // Already read as the first root.
                if skippingTabs, index > 0, role == "AXTabGroup" { continue }
                queue.append(contentsOf: values[5] as? [AXUIElement] ?? [])
                guard let origin = point(values[3]), let size = size(values[4]), size.width > 1, size.height > 1,
                      bounds.contains(CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)) else { continue }
                if textRoles.contains(role), result.texts.count < maxTexts,
                   let text = firstText(values, [8, 1, 2]) {
                    result.texts.append(text)
                    placed.append((text, CGRect(origin: origin, size: size)))
                }
                guard actionable.contains(role) || (maybeClickable.contains(role) && isClickable(node)) else { continue }
                let label = firstText(values, [1, 2, 6, 7]) ?? innerText(node)
                let isHidden = boxes.contains(role) && isPrivate(node, label)
                result.controls.append(.init(ref: node, role: role, label: label, frame: .init(origin: origin, size: size),
                                             value: isHidden ? "" : value(of: node, role, label, values),
                                             isPrivate: isHidden, isEmpty: isHidden && firstText(values, [8]) == nil))
            }
        }
        result.controls = result.controls.map { control in
            guard !control.label.contains(where: \.isLetter) else { return control }
            var named = control
            named.near = rowText(beside: control.frame, in: placed)
            return named
        }
        return result
    }

    /// The control at a point, so a click by position still gets a safety check by name.
    static func control(at point: CGPoint) -> ScreenElement? {
        var found: AXUIElement?
        let system = AXUIElementCreateSystemWide()
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &found) == .success, let found
        else { return nil }
        var node = found
        for _ in 0..<4 { // The hit is often the text inside a button.
            let values = read(node), role = values[0] as? String ?? ""
            if actionable.contains(role) {
                return ScreenElement(ref: node, role: role, label: firstText(values, [1, 2, 6, 7]) ?? innerText(node),
                                     frame: frame(of: node) ?? .zero)
            }
            guard let parent = element(node, kAXParentAttribute) else { break }
            node = parent
        }
        // Some pages draw their own buttons. The words on them still say what they do.
        let values = read(found), label = firstText(values, [1, 2, 6, 7]) ?? innerText(found)
        guard !label.isEmpty, label.count <= longestButtonName else { return nil }
        return ScreenElement(ref: found, role: values[0] as? String ?? "", label: label, frame: frame(of: found) ?? .zero)
    }
    private static let longestButtonName = 40

    static func frame(of element: AXUIElement) -> CGRect? {
        let values = read(element)
        guard let origin = point(values[3]), let size = size(values[4]) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    private static func children(_ node: AXUIElement) -> [AXUIElement] { read(node)[5] as? [AXUIElement] ?? [] }

    private static let valueRoles: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox", "AXPopUpButton", "AXCheckBox", "AXRadioButton", "AXSlider"]

    private static let boxes: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox"]

    /// Current contents, except anything private.
    private static func value(of node: AXUIElement, _ role: String, _ label: String, _ values: [Any]) -> String {
        guard valueRoles.contains(role), !isPrivate(node, label) else { return "" }
        if let number = values[8] as? NSNumber { return number.stringValue }
        return firstText(values, [8]) ?? ""
    }

    static func isPrivate(_ node: AXUIElement, _ label: String) -> Bool {
        var subrole: CFTypeRef?
        AXUIElementCopyAttributeValue(node, kAXSubroleAttribute as CFString, &subrole)
        return subrole as? String == kAXSecureTextFieldSubrole || PrivateFields.contains(label)
    }

    /// Only what is written in a box, without the name of the box.
    static func written(in box: AXUIElement) -> String { read(box)[8] as? String ?? "" }

    static func currentValue(_ node: AXUIElement) -> String {
        let values = read(node)
        return [8, 1].compactMap { values[$0] as? String }.joined(separator: " ")
    }

    /// Text on the same row, so a plus button reads as "Adults 2" and not as the button below it.
    private static func rowText(beside control: CGRect, in texts: [(text: String, frame: CGRect)]) -> String {
        texts.filter { abs($0.frame.midY - control.midY) < rowHeight && abs($0.frame.midX - control.midX) < rowReach }
            .sorted { $0.frame.minX < $1.frame.minX }.prefix(4).map(\.text).joined(separator: " ")
    }

    static func focusedField(in app: NSRunningApplication) -> (ref: AXUIElement, role: String, label: String)? {
        guard let field = element(AXUIElementCreateApplication(app.processIdentifier), kAXFocusedUIElementAttribute) else { return nil }
        let values = read(field)
        return (field, values[0] as? String ?? "", [1, 2, 6].compactMap { values[$0] as? String }.joined(separator: " "))
    }

    /// True for anything inside a web page, false for the browser's own controls.
    static func isOnPage(_ node: AXUIElement) -> Bool {
        var next: AXUIElement? = node
        for _ in 0..<60 {
            guard let current = next else { return false }
            if read(current)[0] as? String == "AXWebArea" { return true }
            next = element(current, kAXParentAttribute)
        }
        return true
    }

    private static func isClickable(_ node: AXUIElement) -> Bool {
        var names: CFArray?
        AXUIElementCopyActionNames(node, &names)
        return (names as? [String])?.contains(kAXPressAction) ?? false
    }

    private static func firstText(_ values: [Any], _ order: [Int]) -> String? {
        order.compactMap { values[$0] as? String }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty }
    }

    private static func innerText(_ node: AXUIElement) -> String {
        var queue = children(node), next = 0, words: [String] = []
        while next < queue.count, next < 12, words.count < 4 {
            let values = read(queue[next])
            if let text = firstText(values, [8, 1, 2]) { words.append(text) } else {
                queue.append(contentsOf: values[5] as? [AXUIElement] ?? [])
            }
            next += 1
        }
        return words.joined(separator: " ")
    }

    /// One round trip for all attributes. Much faster than asking for each in turn.
    private static func read(_ node: AXUIElement) -> [Any] {
        var values: CFArray?
        let status = AXUIElementCopyMultipleAttributeValues(node, attributes, [], &values)
        let empty = [Any](repeating: NSNull(), count: CFArrayGetCount(attributes))
        guard status == .success, let list = values as? [Any], list.count == empty.count else { return empty }
        return list
    }

    private static func element(_ node: AXUIElement, _ name: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(node, name as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func axValue(_ any: Any) -> AXValue? {
        let ref = any as CFTypeRef
        return CFGetTypeID(ref) == AXValueGetTypeID() ? (ref as! AXValue) : nil
    }

    private static func point(_ any: Any) -> CGPoint? {
        var result = CGPoint.zero
        guard let value = axValue(any), AXValueGetValue(value, .cgPoint, &result) else { return nil }
        return result
    }

    private static func size(_ any: Any) -> CGSize? {
        var result = CGSize.zero
        guard let value = axValue(any), AXValueGetValue(value, .cgSize, &result) else { return nil }
        return result
    }
}
