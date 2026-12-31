import Carbon.HIToolbox
import Foundation

/// System-wide shortcuts: one to talk, which the person can change, and Option+Escape to stop.
@MainActor
enum HotKeys {
    private static var actions: [UInt32: () -> Void] = [:]
    private static var talkKey: EventHotKeyRef?
    private static var stopKey: EventHotKeyRef?

    static func install(talk: @escaping () -> Void, stop: @escaping () -> Void, shortcut: Shortcut) -> Bool {
        actions = [1: talk, 2: stop]
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let number = id.id
            MainActor.assumeIsolated { HotKeys.actions[number]?() }
            return noErr
        }, 1, &kind, nil, nil)
        stopKey = register(UInt32(kVK_Escape), UInt32(optionKey), id: 2)
        return setTalk(shortcut) && stopKey != nil
    }

    static func setTalk(_ shortcut: Shortcut) -> Bool {
        pauseTalk()
        talkKey = register(shortcut.key, shortcut.modifiers, id: 1)
        return talkKey != nil
    }

    /// Right after an update the old copy still holds the shortcuts for a moment, so a failed start is worth another go.
    static func retry(_ shortcut: Shortcut) -> Bool {
        if stopKey == nil { stopKey = register(UInt32(kVK_Escape), UInt32(optionKey), id: 2) }
        return setTalk(shortcut) && stopKey != nil
    }

    /// Lets the settings page hear the shortcut while a new one is being picked.
    static func pauseTalk() {
        if let talkKey { UnregisterEventHotKey(talkKey) }
        talkKey = nil
    }

    /// Asks for the keys exclusively. An ordinary request always succeeds, but hears nothing when another app holds them exclusively.
    private static func register(_ key: UInt32, _ modifiers: UInt32, id: UInt32) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(key, modifiers, EventHotKeyID(signature: 0x4E4D424C, id: id),
                                         GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        if status != noErr { NSLog("Nimble: shortcut %u is taken (%d)", id, status) }
        return status == noErr ? ref : nil
    }
}
