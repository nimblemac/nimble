import ServiceManagement

/// Opens Nimble when the Mac starts. The Mac keeps the choice itself, under Login Items.
@MainActor
enum StartUp {
    static let problem = "Your Mac didn't allow that. Add Nimble in System Settings > General > Login Items."
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns false when the Mac said no.
    static func set(_ isOn: Bool) -> Bool {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return self.isOn == isOn
        } catch { return false }
    }
}
