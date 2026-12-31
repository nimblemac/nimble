import AVFoundation
import CoreAudio

/// Points Nimble at the microphone the person picked. If it is unplugged, the Mac's own choice is used.
enum Microphone {
    static func use(_ id: String, on node: AVAudioInputNode) {
        guard let unit = node.audioUnit, !id.isEmpty, var device = number(of: id) else { return }
        AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device,
                             UInt32(MemoryLayout<AudioDeviceID>.size))
    }

    private static func number(of id: String) -> AudioDeviceID? {
        var name = id as CFString
        return withUnsafeMutablePointer(to: &name) {
            read(kAudioHardwarePropertyTranslateUIDToDevice, UInt32(MemoryLayout<CFString>.size), $0)
        }
    }

    private static func read(_ what: AudioObjectPropertySelector, _ size: UInt32 = 0, _ detail: UnsafeRawPointer? = nil) -> AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var device = AudioDeviceID(kAudioObjectUnknown), length = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, size, detail, &length, &device)
        return status == noErr && device != kAudioObjectUnknown ? device : nil
    }
}
