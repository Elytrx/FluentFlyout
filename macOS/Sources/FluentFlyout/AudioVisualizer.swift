import Accelerate
import CoreMedia
import ScreenCaptureKit
import SwiftUI

@MainActor
final class AudioVisualizer: ObservableObject {
    enum State { case off, starting, listening, unavailable }

    @Published private(set) var state: State = .off
    @Published private(set) var levels = Array(repeating: Float(0), count: AudioSpectrum.bandCount)
    private let demo: Bool
    private var capture: SCStream?
    private var receiver: SpectrumReceiver?
    private var runID: UUID?
    private var silenceTask: Task<Void, Never>?
    private var lastSample: ContinuousClock.Instant?

    init(demo: Bool) { self.demo = demo }

    func toggle() {
        if runID != nil {
            stop()
        } else {
            let id = UUID()
            runID = id
            state = .starting
            Task { await start(id: id) }
        }
    }

    func stop() {
        runID = nil
        silenceTask?.cancel()
        silenceTask = nil
        lastSample = nil
        state = .off
        levels = Self.silence
        if let capture { capture.stopCapture(completionHandler: nil) }
        capture = nil
        receiver = nil
    }

    private func start(id: UUID) async {
        guard runID == id else { return }
        if demo {
            state = .listening
            let tone = (0..<AudioSpectrum.frameCount).map {
                0.15 * sin(2 * Float.pi * Float($0) * 440 / 48_000)
            }
            if let spectrum = AudioSpectrum() { levels = spectrum.measure(tone, rate: 48_000) }
            return
        }
        do {
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard runID == id else { return }
            guard let display = content.displays.first,
                  let receiver = SpectrumReceiver(
                    levels: { [weak self] values in
                        Task { @MainActor in self?.receive(values, id: id) }
                    },
                    stopped: { [weak self] in
                        Task { @MainActor in self?.fail(id: id) }
                    }
                  ) else { fail(id: id); return }

            let settings = SCStreamConfiguration()
            settings.capturesAudio = true
            settings.excludesCurrentProcessAudio = true
            settings.channelCount = 1
            settings.sampleRate = 48_000
            settings.width = 64
            settings.height = 64
            settings.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            let filter = SCContentFilter(display: display, excludingWindows: [])
            let stream = SCStream(filter: filter, configuration: settings, delegate: receiver)
            // Subscribe only to audio. No display frames or microphone samples are delivered to the app.
            try stream.addStreamOutput(receiver, type: .audio, sampleHandlerQueue: receiver.queue)
            try await stream.startCapture()
            guard runID == id else {
                try? await stream.stopCapture()
                return
            }
            self.receiver = receiver
            capture = stream
            state = .listening
            silenceTask = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(250))
                    guard !Task.isCancelled, let self else { return }
                    if let lastSample, lastSample.duration(to: .now) > .milliseconds(300) {
                        levels = Self.silence
                        self.lastSample = nil
                    }
                }
            }
        } catch {
            fail(id: id)
        }
    }

    private func receive(_ values: [Float], id: UUID) {
        guard runID == id else { return }
        lastSample = .now
        levels = zip(levels, values).map { previous, current in
            current >= previous ? current : previous * 0.64 + current * 0.36
        }
    }

    private func fail(id: UUID) {
        guard runID == id else { return }
        stop()
        state = .unavailable
    }

    private static let silence = Array(repeating: Float(0), count: AudioSpectrum.bandCount)
}

private final class SpectrumReceiver: NSObject, SCStreamOutput, SCStreamDelegate {
    let queue = DispatchQueue(label: "io.github.elytrx.fluentflyout.audio")
    private let spectrum: AudioSpectrum
    private let levels: @Sendable ([Float]) -> Void
    private let stopped: @Sendable () -> Void
    private var samples: [Float] = []

    init?(levels: @escaping @Sendable ([Float]) -> Void, stopped: @escaping @Sendable () -> Void) {
        guard let spectrum = AudioSpectrum() else { return nil }
        self.spectrum = spectrum
        self.levels = levels
        self.stopped = stopped
        super.init()
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) { stopped() }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, buffer.isValid,
              let format = buffer.formatDescription?.audioStreamBasicDescription,
              format.mFormatID == kAudioFormatLinearPCM,
              format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.mBitsPerChannel == 32, format.mChannelsPerFrame == 1,
              format.mSampleRate > 0 else { return }
        try? buffer.withAudioBufferList { list, _ in
            guard let audio = list.first, let data = audio.mData else { return }
            let frames = Int(audio.mDataByteSize) / MemoryLayout<Float>.stride
            let values = UnsafeBufferPointer(start: data.assumingMemoryBound(to: Float.self), count: frames)
            let size = AudioSpectrum.frameCount
            if frames >= size {
                levels(spectrum.measure(Array(values.suffix(size)), rate: format.mSampleRate))
                samples.removeAll(keepingCapacity: true)
            } else {
                samples.append(contentsOf: values)
                if samples.count >= size {
                    levels(spectrum.measure(Array(samples.prefix(size)), rate: format.mSampleRate))
                    samples.removeFirst(size)
                }
            }
        }
    }
}

final class AudioSpectrum {
    static let frameCount = 2048
    private static let edges: [Double] = [45, 90, 135, 200, 300, 440, 650, 950, 1400, 2100, 3100, 4600, 6800, 10000, 16000]
    static let bandCount = edges.count - 1
    private let transform: vDSP_DFT_Setup
    private let window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                                     count: frameCount, isHalfWindow: false)
    private let zeros = Array(repeating: Float(0), count: frameCount)
    private var real = Array(repeating: Float(0), count: frameCount)
    private var imaginary = Array(repeating: Float(0), count: frameCount)

    init?() {
        guard let transform = vDSP_DFT_zop_CreateSetup(nil, vDSP_Length(Self.frameCount), .FORWARD) else { return nil }
        self.transform = transform
    }

    deinit { vDSP_DFT_DestroySetup(transform) }

    func measure(_ samples: [Float], rate: Double) -> [Float] {
        let input = vDSP.multiply(samples, window)
        vDSP_DFT_Execute(transform, input, zeros, &real, &imaginary)
        let binWidth = rate / Double(Self.frameCount)
        return zip(Self.edges, Self.edges.dropFirst()).map { low, high in
            let start = max(1, Int(ceil(low / binWidth)))
            let end = min(Self.frameCount / 2, Int(ceil(high / binWidth)))
            guard start < end else { return 0 }
            var power: Float = 0
            for bin in start..<end {
                power = max(power, real[bin] * real[bin] + imaginary[bin] * imaginary[bin])
            }
            let amplitude = sqrt(power) * 4 / Float(Self.frameCount)
            let decibels = 20 * log10(max(amplitude, 0.00001))
            return min(1, max(0, (decibels + 62) / 56))
        }
    }
}

struct AudioVisualizerView: View {
    @ObservedObject var visualizer: AudioVisualizer
    let accent: Color
    var height: CGFloat = 28

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 10) {
                Button { visualizer.toggle() } label: {
                    Label(label, systemImage: "waveform")
                        .labelStyle(.iconOnly)
                        .frame(width: 28, height: height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(label)
                .accessibilityLabel(label)
                .foregroundStyle(visualizer.state == .listening ? accent : .secondary)

                Canvas { context, size in
                    let width = size.width / CGFloat(visualizer.levels.count)
                    for (index, level) in visualizer.levels.enumerated() {
                        let barHeight = max(2, size.height * CGFloat(level))
                        let bar = CGRect(x: CGFloat(index) * width + width * 0.15,
                                         y: size.height - barHeight, width: width * 0.7, height: barHeight)
                        context.fill(Path(roundedRect: bar, cornerRadius: min(3, bar.width / 2)),
                                     with: .color(accent.opacity(level > 0 ? 0.88 : 0.24)))
                    }
                }
                .frame(height: height)
                .accessibilityHidden(true)
            }
            if visualizer.state == .unavailable {
                Text("Allow screen and system audio recording in Privacy & Security, then try again.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var label: String {
        switch visualizer.state {
        case .off: return "Start sound visualizer"
        case .starting: return "Cancel sound visualizer"
        case .listening: return "Stop sound visualizer"
        case .unavailable: return "Retry sound visualizer"
        }
    }
}
