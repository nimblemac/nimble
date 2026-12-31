import AppKit
import Observation

/// Knows when the pointer is over the visible part of the bar. Everywhere else, clicks go to the app behind it.
@MainActor @Observable
final class PointerWatch {
    private(set) var isInside = false
    @ObservationIgnored private weak var panel: NSPanel?
    @ObservationIgnored private var area = NSRect.zero
    @ObservationIgnored private var monitors: [Any] = []
    /// The pointer can rest exactly on the top edge of the screen.
    private static let reach = 2.0

    func start(_ panel: NSPanel) {
        self.panel = panel
        guard monitors.isEmpty else { return check() }
        let moves: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        monitors = [NSEvent.addGlobalMonitorForEvents(matching: moves) { [weak self] _ in MainActor.assumeIsolated { self?.check() } },
                    NSEvent.addLocalMonitorForEvents(matching: moves) { [weak self] event in MainActor.assumeIsolated { self?.check() }; return event }].compactMap { $0 }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        isInside = false
        panel?.ignoresMouseEvents = false
    }

    func use(_ area: NSRect) {
        self.area = NSRect(x: area.minX, y: area.minY, width: area.width, height: area.height + Self.reach)
        check()
    }

    func check() {
        guard !monitors.isEmpty else { return }
        let isOver = area.contains(NSEvent.mouseLocation)
        if panel?.ignoresMouseEvents != !isOver { panel?.ignoresMouseEvents = !isOver }
        if isInside != isOver { isInside = isOver }
    }
}
