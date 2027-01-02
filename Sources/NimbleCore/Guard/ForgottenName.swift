/// A small AI sometimes fills in the day and time, and forgets what the thing is called.
public enum ForgottenName {
    private static let names: Set<String> = ["title", "subject", "event title", "event name"]
    private static let boxes: Set<String> = ["AXTextField", "AXTextArea", "AXComboBox"]

    public static func hint(in controls: [ScreenText.Control]) -> String? {
        let empty = controls.first { item in
            boxes.contains(item.role) && item.value.isEmpty && names.contains(item.label.lowercased().filter { $0.isLetter || $0 == " " })
        }
        return empty.map { "The “\($0.label)” box is still empty. Put what it's called there. If you put the name in another box, clear that box." }
    }
}
