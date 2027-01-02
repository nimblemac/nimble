import Foundation

/// Settings pages and folders that open directly.
enum MacPlaces {
    private static let settings: [String: String] = [
        "wifi": "com.apple.wifi-settings-extension", "wi-fi": "com.apple.wifi-settings-extension",
        "bluetooth": "com.apple.BluetoothSettings", "sound": "com.apple.Sound-Settings.extension",
        "display": "com.apple.Displays-Settings.extension", "displays": "com.apple.Displays-Settings.extension",
        "battery": "com.apple.Battery-Settings.extension", "keyboard": "com.apple.Keyboard-Settings.extension",
        "notification": "com.apple.Notifications-Settings.extension", "notifications": "com.apple.Notifications-Settings.extension",
        "appearance": "com.apple.Appearance-Settings.extension", "network": "com.apple.Network-Settings.extension",
        "wallpaper": "com.apple.Wallpaper-Settings.extension", "privacy": "com.apple.settings.PrivacySecurity.extension", "security": "com.apple.settings.PrivacySecurity.extension", "privacy and security": "com.apple.settings.PrivacySecurity.extension",
        "focus": "com.apple.Focus-Settings.extension", "do not disturb": "com.apple.Focus-Settings.extension", "update": "com.apple.Software-Update-Settings.extension", "software update": "com.apple.Software-Update-Settings.extension",
        "storage": "com.apple.settings.Storage", "trackpad": "com.apple.Trackpad-Settings.extension", "mouse": "com.apple.Mouse-Settings.extension", "printer": "com.apple.Print-Scan-Settings.extension", "accessibility": "com.apple.Accessibility-Settings.extension",
        "siri": "com.apple.Siri-Settings.extension", "screen time": "com.apple.Screen-Time-Settings.extension", "date and time": "com.apple.Date-Time-Settings.extension", "language": "com.apple.Localization-Settings.extension", "lock screen": "com.apple.Lock-Screen-Settings.extension",
        "dock": "com.apple.Desktop-Settings.extension", "login items": "com.apple.LoginItems-Settings.extension", "sharing": "com.apple.Sharing-Settings.extension", "control center": "com.apple.ControlCenter-Settings.extension", "time machine": "com.apple.Time-Machine-Settings.extension",
        "touch id": "com.apple.Touch-ID-Settings.extension", "users": "com.apple.Users-Groups-Settings.extension", "apple id": "com.apple.systempreferences.AppleIDSettings", "icloud": "com.apple.systempreferences.AppleIDSettings",
    ]
    private static let folders: [String: String] = [
        "downloads": "Downloads", "documents": "Documents", "desktop": "Desktop", "pictures": "Pictures", "movies": "Movies", "trash": ".Trash", "trash can": ".Trash", "music folder": "Music", "home folder": "",
    ]

    /// The settings page for something the Mac can't switch by itself, such as Bluetooth. The AI finishes it from there.
    static func toSwitch(_ phrase: String) -> String? {
        guard let parts = QuickRequest.match("(?:turn on|turn off|enable|disable|switch on|switch off|connect to|connect|pair|disconnect)(?: my| the)? (.+)", phrase) else { return nil }
        let name = parts[0], page = ["airpods", "headphones", "speaker", "earbuds", "keyboard", "mouse"].contains { name.hasSuffix($0) } ? "bluetooth" : ["night shift", "true tone"].contains(name) ? "displays" : name == "low power mode" ? "battery" : name
        return settings[page].map { "x-apple.systempreferences:" + $0 }
    }

    static func address(_ spoken: String) -> String? {
        let name = spoken.replacingOccurrences(of: "^(?:my|the) ", with: "", options: .regularExpression)
        if name.hasSuffix(" settings"), let page = settings[String(name.dropLast(9))] { return "x-apple.systempreferences:" + page }
        if ["applications", "applications folder", "apps folder"].contains(name) { return "file:///Applications/" }
        let folder = name.hasSuffix(" folder") ? String(name.dropLast(7)) : name
        return folders[folder].map { FileManager.default.homeDirectoryForCurrentUser.appending(path: $0, directoryHint: .isDirectory).absoluteString }
    }
}
