import AppKit
import EventKit
import IOKit.ps
import NimbleCore

/// Carries out the things the Mac can do at once. Returns what to show, when there is something to say.
@MainActor
final class MacActions {
    /// Called when a timer is over.
    var onTimer: (String) -> Void = { _ in }
    private var timers: [Task<Void, Never>] = []
    private let reminders = EKEventStore()
    private static let brightnessStep: Float = 0.15

    func run(_ action: MacAction) async throws -> String? {
        switch action {
        case .volume(let level): try script("set volume output volume \(level) without output muted"); return "Volume \(level)%"
        case .unmute: try script("set volume without output muted"); return "Sound is on"
        case .brighter: return try brightness(Self.brightnessStep)
        case .darker: return try brightness(-Self.brightnessStep)
        case .darkMode(let isOn): return try darkMode(isOn)
        case .wifi(let isOn): return try wifi(isOn)
        case .hideAll:
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular { app.hide() }
            return "Here’s your desktop"
        case .sleep: try start("/usr/bin/pmset", ["sleepnow"]); return "Good night"
        case .power(let power): try await appleMenu(power.rawValue); return nil
        case .browser: try await frontBrowser(); return nil
        case .tell(let fact): return tell(fact)
        case .say(let words): return words
        case .timer(let seconds): return timer(seconds)
        case .stopTimers:
            guard !timers.isEmpty else { return "No timer is running" }
            timers.forEach { $0.cancel() }
            timers = []
            return "Timer stopped"
        case .remind(let title, let date): return try await remind(title, date)
        }
    }

    // MARK: Screen and sound

    private func script(_ source: String) throws {
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        if error != nil { throw ActionError(message: "I couldn't change the volume.") }
    }

    private static func function<Shape>(_ library: String, _ name: String, as shape: Shape.Type) -> Shape? {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/\(library).framework/\(library)", RTLD_LAZY), let symbol = dlsym(handle, name) else { return nil }
        return unsafeBitCast(symbol, to: shape)
    }

    private func brightness(_ change: Float) throws -> String {
        var now: Float = 0
        guard let get = Self.function("DisplayServices", "DisplayServicesGetBrightness", as: (@convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32).self),
              let set = Self.function("DisplayServices", "DisplayServicesSetBrightness", as: (@convention(c) (UInt32, Float) -> Int32).self),
              get(CGMainDisplayID(), &now) == 0 else { throw ActionError(message: "This screen's brightness can only be changed on the screen itself.") }
        let next = min(1, max(0.05, now + change))
        guard set(CGMainDisplayID(), next) == 0 else { throw ActionError(message: "I couldn't change the brightness.") }
        return "Brightness \(Int((next * 100).rounded()))%"
    }

    private func darkMode(_ isOn: Bool) throws -> String {
        guard let set = Self.function("SkyLight", "SLSSetAppearanceThemeLegacy", as: (@convention(c) (Bool) -> Void).self) else {
            guard let page = URL(string: "x-apple.systempreferences:com.apple.Appearance-Settings.extension") else { throw ActionError(message: "I couldn't change that.") }
            NSWorkspace.shared.open(page)
            return "Pick it here"
        }
        set(isOn)
        return isOn ? "Dark mode is on" : "Light mode is on"
    }

    // MARK: The Mac itself

    @discardableResult
    private func start(_ program: String, _ words: [String]) throws -> String {
        let task = Process(), pipe = Pipe()
        (task.executableURL, task.arguments, task.standardOutput, task.standardError) = (URL(fileURLWithPath: program), words, pipe, FileHandle.nullDevice)
        do { try task.run() } catch { throw ActionError(message: "Your Mac didn't let me do that.") }
        let said = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        task.waitUntilExit()
        guard task.terminationStatus == 0 else { throw ActionError(message: "Your Mac didn't let me do that.") }
        return said
    }

    private func wifi(_ isOn: Bool) throws -> String {
        let ports = try start("/usr/sbin/networksetup", ["-listallhardwareports"]).components(separatedBy: "Hardware Port: ")
        guard let port = ports.first(where: { $0.hasPrefix("Wi-Fi") })?.components(separatedBy: "Device: ").last?.split(whereSeparator: \.isWhitespace).first else { throw ActionError(message: "This Mac has no Wi-Fi.") }
        try start("/usr/sbin/networksetup", ["-setairportpower", String(port), isOn ? "on" : "off"])
        return isOn ? "Wi-Fi is on" : "Wi-Fi is off"
    }

    /// The same as choosing it in the Apple menu, so macOS asks before anything closes.
    private func appleMenu(_ name: String) async throws {
        guard let app = NSWorkspace.shared.frontmostApplication, let item = ScreenReader.appleMenuItem(name, of: app),
              AXUIElementPerformAction(item, kAXPressAction as CFString) == .success else { throw ActionError(message: "I couldn't find that in the Apple menu.") }
    }

    private func frontBrowser() async throws {
        if let front = NSWorkspace.shared.frontmostApplication, ScreenReader.isBrowser(front) { return }
        guard let page = URL(string: "https://nimblemac.com"), let browser = NSWorkspace.shared.urlForApplication(toOpen: page) else { throw ActionError(message: "I can't find your browser.") }
        let app = try await NSWorkspace.shared.openApplication(at: browser, configuration: .init()), deadline = ContinuousClock.now + .seconds(5)
        while NSWorkspace.shared.frontmostApplication != app {
            guard ContinuousClock.now < deadline else { throw ActionError(message: "Your browser didn't open.") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: Answers

    private func tell(_ fact: MacAction.Fact) -> String {
        switch fact {
        case .time: return "It’s \(Date.now.formatted(date: .omitted, time: .shortened))"
        case .day: return Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(Locale(identifier: "en_US")))
        case .battery: return Self.battery() ?? "This Mac has no battery"
        case .storage:
            let space = try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            return space.map { "\(ByteCountFormatter.string(fromByteCount: $0, countStyle: .file)) free" } ?? "I can’t see that"
        }
    }

    private static func battery() -> String? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let facts = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any], let level = facts[kIOPSCurrentCapacityKey] as? Int else { continue }
            return "Battery \(level)%" + (facts[kIOPSIsChargingKey] as? Bool == true ? ", charging" : "")
        }
        return nil
    }

    // MARK: Timers and reminders

    private func timer(_ seconds: Int) -> String {
        let form = DateComponentsFormatter()
        (form.unitsStyle, form.allowedUnits) = (.full, [.hour, .minute, .second])
        let length = form.string(from: Double(seconds)) ?? "\(seconds) seconds"
        timers.append(Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            self?.onTimer("Time’s up! That was \(length)")
        })
        return "Timer set for \(length)"
    }

    /// Kept in Apple's Reminders, so it also reaches their phone and still works when Nimble is closed.
    private func remind(_ title: String, _ date: Date?) async throws -> String {
        guard (try? await reminders.requestFullAccessToReminders()) == true else {
            throw ActionError(message: "Turn on Nimble in System Settings > Privacy & Security > Reminders, then say it again.")
        }
        let item = EKReminder(eventStore: reminders)
        item.title = title
        item.calendar = reminders.defaultCalendarForNewReminders()
        if let date {
            item.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            item.addAlarm(EKAlarm(absoluteDate: date))
        }
        do { try reminders.save(item, commit: true) } catch { throw ActionError(message: "Reminders didn't save it: \(error.localizedDescription)") }
        guard let date else { return "Added to Reminders" }
        let isToday = Calendar.current.isDateInToday(date)
        return "I’ll remind you \(isToday ? "" : date.formatted(.dateTime.weekday(.wide).locale(Locale(identifier: "en_US"))) + " ")at \(date.formatted(date: .omitted, time: .shortened))"
    }
}
