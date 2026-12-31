import AppKit
import Carbon.HIToolbox
import NimbleCore

/// Sends keyboard, mouse and scroll events.
enum InputSender {
    private static let named: [String: Int] = [
        "return": kVK_Return, "tab": kVK_Tab, "space": kVK_Space, "escape": kVK_Escape, "delete": kVK_Delete,
        "up": kVK_UpArrow, "down": kVK_DownArrow, "left": kVK_LeftArrow, "right": kVK_RightArrow,
    ]
    private static let flags: [Modifier: CGEventFlags] = [
        .command: .maskCommand, .shift: .maskShift, .option: .maskAlternate, .control: .maskControl,
    ]
    private static let typingChunk = 20

    static func press(_ combo: KeyCombo) -> Bool {
        guard let code = named[combo.key] ?? keyCode(for: combo.key) else { return false }
        let mask = combo.modifiers.reduce(into: CGEventFlags()) { $0.insert(flags[$1] ?? []) }
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(code), keyDown: isDown)
            event?.flags = mask
            event?.post(tap: .cghidEventTap)
        }
        return true
    }

    /// The play and skip keys found on a Mac keyboard. They reach whichever app is playing.
    static func press(_ change: MediaChange) {
        let key = switch change { case .playPause: 16; case .next: 17; case .previous: 18 }
        for state in [0xA, 0xB] { // Down, then up.
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)), timestamp: 0,
                               windowNumber: 0, context: nil, subtype: 8, data1: key << 16 | state << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    static func type(_ text: String) {
        let units = Array(text.utf16)
        for start in stride(from: 0, to: units.count, by: typingChunk) {
            let chunk = Array(units[start..<min(start + typingChunk, units.count)])
            for isDown in [true, false] {
                let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: isDown)
                event?.flags = []
                event?.keyboardSetUnicodeString(stringLength: chunk.count, unicodeString: chunk)
                event?.post(tap: .cghidEventTap)
            }
        }
    }

    static func click(at point: CGPoint) {
        for type in [CGEventType.mouseMoved, .leftMouseDown, .leftMouseUp] {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?
                .post(tap: .cghidEventTap)
        }
    }

    static func drag(from start: CGPoint, to end: CGPoint) async throws {
        func post(_ type: CGEventType, _ point: CGPoint) {
            CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
        }
        post(.mouseMoved, start)
        post(.leftMouseDown, start)
        for step in 1...8 {
            let part = Double(step) / 8
            try? await Task.sleep(for: .milliseconds(12))
            post(.leftMouseDragged, CGPoint(x: start.x + (end.x - start.x) * part, y: start.y + (end.y - start.y) * part))
        }
        post(.leftMouseUp, end) // Always released, even if the request was stopped.
    }

    static func scroll(_ direction: Direction, pixels: Int32, at point: CGPoint) {
        let vertical = direction == .up ? pixels : direction == .down ? -pixels : 0
        let horizontal = direction == .left ? pixels : direction == .right ? -pixels : 0
        let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 2,
                            wheel1: vertical, wheel2: horizontal, wheel3: 0)
        event?.location = point
        event?.post(tap: .cghidEventTap)
    }

    /// Looks the key up in the current keyboard layout, so shortcuts work on non-US keyboards.
    private static func keyCode(for character: String) -> Int? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes -> Int? in
            guard let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress else { return nil }
            return (0..<128).first { code in
                var dead: UInt32 = 0, length = 0, chars = [UniChar](repeating: 0, count: 4)
                UCKeyTranslate(layout, UInt16(code), UInt16(kUCKeyActionDown), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, 4, &length, &chars)
                return length > 0 && String(utf16CodeUnits: chars, count: length) == character
            }
        }
    }
}
