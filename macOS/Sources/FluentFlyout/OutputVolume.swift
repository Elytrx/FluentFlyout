import AudioToolbox
import CoreAudio

struct OutputVolume: Equatable {
    let device: AudioDeviceID
    let level: Double?
    let canAdjust: Bool
    let muted: Bool?
    let canMute: Bool

    static func read() -> Self? {
        guard let device = defaultOutput else { return nil }
        let volume = volumeProperty(for: device)
        let mute = outputProperty(kAudioDevicePropertyMute)
        return Self(
            device: device,
            level: read(device, volume, initial: Float32(0)).map(Double.init),
            canAdjust: isSettable(device, volume),
            muted: read(device, mute, initial: UInt32(0)).map { $0 != 0 },
            canMute: isSettable(device, mute)
        )
    }

    func setLevel(_ value: Double) {
        guard value.isFinite, Self.defaultOutput == device else { return }
        Self.write(device, Self.volumeProperty(for: device), value: Float32(min(max(value, 0), 1)))
    }

    func setMuted(_ value: Bool) {
        guard Self.defaultOutput == device else { return }
        Self.write(device, Self.outputProperty(kAudioDevicePropertyMute), value: UInt32(value ? 1 : 0))
    }

    private static var defaultOutput: AudioDeviceID? {
        let property = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard let device = read(AudioObjectID(kAudioObjectSystemObject), property, initial: AudioDeviceID(0)),
              device != kAudioObjectUnknown else { return nil }
        return device
    }

    private static func volumeProperty(for device: AudioDeviceID) -> AudioObjectPropertyAddress {
        let main = outputProperty(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        return isSettable(device, main) ? main : outputProperty(kAudioDevicePropertyVolumeScalar)
    }

    private static func outputProperty(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain
        )
    }

    private static func isSettable(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress) -> Bool {
        var address = address
        var settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(device, &address) else { return false }
        return AudioObjectIsPropertySettable(device, &address, &settable) == noErr && settable.boolValue
    }

    private static func read<Value>(
        _ device: AudioDeviceID, _ address: AudioObjectPropertyAddress, initial: Value
    ) -> Value? {
        var address = address
        var value = initial
        var size = UInt32(MemoryLayout<Value>.size)
        guard AudioObjectHasProperty(device, &address) else { return nil }
        let result = withUnsafeMutableBytes(of: &value) {
            AudioObjectGetPropertyData(device, &address, 0, nil, &size, $0.baseAddress!)
        }
        return result == noErr ? value : nil
    }

    private static func write<Value>(_ device: AudioDeviceID, _ address: AudioObjectPropertyAddress, value: Value) {
        guard isSettable(device, address) else { return }
        var address = address
        withUnsafeBytes(of: value) {
            _ = AudioObjectSetPropertyData(device, &address, 0, nil, UInt32($0.count), $0.baseAddress!)
        }
    }
}
