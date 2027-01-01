import AVFoundation
import CoreAudio

/// Hears what this Mac is playing, so it can be taken out of what the microphone hears.
/// The sound stays in memory for a moment and is never saved, sent or turned into words.
final class PlayedSound: @unchecked Sendable {
    typealias Listener = @Sendable (AVAudioPCMBuffer, Double) -> Void

    private let queue = DispatchQueue(label: "nimble.played-sound", qos: .userInteractive)
    private let onSound: Listener
    private let onNewSpeakers: @Sendable () -> Void
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var reader: AudioDeviceIOProcID?
    private var speakersChanged: AudioObjectPropertyListenerBlock?
    private static let speakers = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)

    init(onNewSpeakers: @escaping @Sendable () -> Void, onSound: @escaping Listener) {
        self.onNewSpeakers = onNewSpeakers
        self.onSound = onSound
    }

    /// Returns at once. Listening to the microphone never waits for this.
    func start() {
        queue.async { [self] in
            open()
            let changed: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self else { return }
                close()
                onNewSpeakers()
                open()
            }
            speakersChanged = changed
            var address = Self.speakers
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, changed)
        }
    }

    func stop() {
        queue.async { [self] in
            if let speakersChanged {
                var address = Self.speakers
                AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, queue, speakersChanged)
            }
            speakersChanged = nil
            close()
        }
    }

    private func open() {
        do { try connect() } catch {
            NSLog("Nimble: can't hear the Mac's own sound: %@", error.localizedDescription)
            close()
        }
    }

    private func connect() throws {
        let everything = CATapDescription(stereoGlobalTapButExcludeProcesses: Self.nimble().map { [$0] } ?? [])
        everything.isPrivate = true
        everything.muteBehavior = .unmuted
        try check(AudioHardwareCreateProcessTap(everything, &tap))
        let parts: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Nimble", kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: everything.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
        ]
        try check(AudioHardwareCreateAggregateDevice(parts as CFDictionary, &device))
        var description = try soundFormat()
        guard let format = AVAudioFormat(streamDescription: &description) else { throw ActionError(message: "Unknown sound format.") }
        let onSound = onSound
        try check(AudioDeviceCreateIOProcIDWithBlock(&reader, device, queue) { _, input, time, _, _ in
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: input, deallocator: nil) else { return }
            onSound(buffer, AVAudioTime.seconds(forHostTime: time.pointee.mHostTime))
        })
        try check(AudioDeviceStart(device, reader))
    }

    /// Nimble's own two quiet sounds don't count as music.
    private static func nimble() -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyTranslatePIDToProcessObject,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = getpid(), process = AudioObjectID(kAudioObjectUnknown), size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, UInt32(MemoryLayout<pid_t>.size), &id, &size, &process)
        return status == noErr && process != kAudioObjectUnknown ? process : nil
    }

    private func soundFormat() throws -> AudioStreamBasicDescription {
        var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal,
                                                 mElement: kAudioObjectPropertyElementMain)
        var format = AudioStreamBasicDescription(), size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format))
        return format
    }

    private func close() {
        if let reader { AudioDeviceStop(device, reader); AudioDeviceDestroyIOProcID(device, reader) }
        if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device) }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        reader = nil
        device = AudioObjectID(kAudioObjectUnknown)
        tap = AudioObjectID(kAudioObjectUnknown)
    }

    private func check(_ status: OSStatus) throws {
        guard status == noErr else { throw NSError(domain: NSOSStatusErrorDomain, code: Int(status)) }
    }
}
