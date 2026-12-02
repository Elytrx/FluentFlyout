import CoreAudio
import Foundation

final class SystemAudioTap {
    private static let setupQueue = DispatchQueue(label: "io.github.elytrx.fluentflyout.audio-setup",
                                                  qos: .userInitiated)
    private var tap = AudioObjectID(kAudioObjectUnknown)
    private var device = AudioObjectID(kAudioObjectUnknown)
    private var callback: AudioDeviceIOProcID?
    private var running = false

    @available(macOS 14.2, *)
    static func start(levels: @escaping @Sendable ([Float]) -> Void) async throws -> SystemAudioTap {
        try await withCheckedThrowingContinuation { continuation in
            setupQueue.async {
                continuation.resume(with: Result { try SystemAudioTap(levels: levels) })
            }
        }
    }

    @available(macOS 14.2, *)
    private init(levels: @escaping @Sendable ([Float]) -> Void) throws {
        guard let accumulator = SpectrumAccumulator(levels: levels) else { throw Failure.unsupportedFormat }
        let description = CATapDescription(monoGlobalTapButExcludeProcesses: [])
        description.name = "FluentFlyout Visualizer"
        description.isPrivate = true
        description.muteBehavior = .unmuted

        do {
            try check(AudioHardwareCreateProcessTap(description, &tap), step: "create audio tap")
            var address = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat,
                                                     mScope: kAudioObjectPropertyScopeGlobal,
                                                     mElement: kAudioObjectPropertyElementMain)
            var format = AudioStreamBasicDescription()
            var size = UInt32(MemoryLayout.size(ofValue: format))
            try check(AudioObjectGetPropertyData(tap, &address, 0, nil, &size, &format), step: "read tap format")
            guard format.mFormatID == kAudioFormatLinearPCM,
                  format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
                  format.mBitsPerChannel == 32, format.mSampleRate.isFinite, format.mSampleRate > 0 else {
                throw Failure.unsupportedFormat
            }
            let rate = format.mSampleRate
            let configuration: [String: Any] = [
                kAudioAggregateDeviceNameKey: "FluentFlyout Audio",
                kAudioAggregateDeviceUIDKey: UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceTapListKey: [[
                    kAudioSubTapUIDKey: description.uuid.uuidString,
                    kAudioSubTapDriftCompensationKey: true
                ]]
            ]
            try check(AudioHardwareCreateAggregateDevice(configuration as CFDictionary, &device),
                      step: "create audio input")

            let queue = DispatchQueue(label: "io.github.elytrx.fluentflyout.audio-tap", qos: .userInitiated)
            try check(AudioDeviceCreateIOProcIDWithBlock(&callback, device, queue) { _, input, _, _, _ in
                let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
                guard let first = buffers.first else { return }
                accumulator.append(first, rate: rate)
            }, step: "attach audio input")
            guard let callback else { throw Failure.unsupportedFormat }
            try check(AudioDeviceStart(device, callback), step: "start audio input")
            running = true
        } catch {
            stop()
            throw error
        }
    }

    deinit { stop() }

    func stop() {
        if let callback {
            if running { AudioDeviceStop(device, callback) }
            AudioDeviceDestroyIOProcID(device, callback)
            self.callback = nil
            running = false
        }
        if device != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(device)
            device = kAudioObjectUnknown
        }
        if #available(macOS 14.2, *), tap != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tap)
            tap = kAudioObjectUnknown
        }
    }

    private enum Failure: Error {
        case unsupportedFormat
        case audioStatus(step: String, status: OSStatus)
    }

    private func check(_ status: OSStatus, step: String) throws {
        if status != noErr { throw Failure.audioStatus(step: step, status: status) }
    }
}
