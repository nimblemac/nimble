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
        "wallpaper": "com.apple.Wallpaper-Settings.extension",
    ]
    private static let folders: [String: String] = [
        "downloads": "Downloads", "documents": "Documents", "desktop": "Desktop", "pictures": "Pictures", "movies": "Movies",
    ]

    static func address(_ spoken: String) -> String? {
        let name = spoken.replacingOccurrences(of: "^(?:my|the) ", with: "", options: .regularExpression)
        if name.hasSuffix(" settings"), let page = settings[String(name.dropLast(9))] { return "x-apple.systempreferences:" + page }
        let folder = name.hasSuffix(" folder") ? String(name.dropLast(7)) : name
        return folders[folder].map { FileManager.default.homeDirectoryForCurrentUser.appending(path: $0, directoryHint: .isDirectory).absoluteString }
    }
}
