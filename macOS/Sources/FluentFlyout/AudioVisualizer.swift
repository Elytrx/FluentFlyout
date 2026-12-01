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
            start()
        }
    }

    func start() {
        guard runID == nil else { return }
        let id = UUID()
        runID = id
        state = .starting
        Task { await start(id: id) }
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
            // Animated preview for exercising the layout without capturing audio.
            let phase = ContinuousClock.now
            silenceTask = Task { [weak self] in
                while !Task.isCancelled, let visualizer = self {
                    let elapsed = phase.duration(to: .now).components
                    let time = Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18
                    let values = (0..<AudioSpectrum.bandCount).map { index -> Float in
                        let x = Double(index)
                        let movement = 0.48 + 0.25 * sin(x * 0.22 - time * 4)
                        return Float(movement + 0.22 * sin(x * 1.9 + time * 6))
                    }
                    visualizer.receive(values, id: id)
                    try? await Task.sleep(for: .milliseconds(40))
                }
            }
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
            samples.append(contentsOf: values.suffix(size))
            if samples.count >= size {
                levels(spectrum.measure(Array(samples.suffix(size)), rate: format.mSampleRate))
                samples.removeFirst(samples.count - size / 2)
            }
        }
    }
}

final class AudioSpectrum {
    static let frameCount = 4096
    static let bandCount = 88
    private static let edges = (0...bandCount).map { 44 * pow(16_000 / 44.0, Double($0) / Double(bandCount)) }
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
            let start = max(1, Int(low / binWidth))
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
    let colors: [Color]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Button { visualizer.toggle() } label: {
                HStack(spacing: 9) {
                    Image(systemName: "waveform")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                    SpectrumView(visualizer: visualizer, colors: colors, compact: true)
                        .frame(height: 15)
                }
                .frame(minHeight: 21)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(visualizer.actionLabel)
            .accessibilityLabel(visualizer.actionLabel)
            if visualizer.state == .unavailable {
                AudioAccessHint()
            }
        }
    }
}

extension AudioVisualizer {
    var actionLabel: String {
        switch state {
        case .off: return "Start sound visualizer"
        case .starting: return "Cancel sound visualizer"
        case .listening: return "Stop sound visualizer"
        case .unavailable: return "Retry sound visualizer"
        }
    }
}

struct AudioAccessHint: View {
    var body: some View {
        Text("Allow screen and system audio recording in Privacy & Security, then try again.")
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

struct SpectrumView: View {
    @ObservedObject var visualizer: AudioVisualizer
    let colors: [Color]
    var compact = false
    var edge: Int?

    var body: some View {
        Canvas { context, size in
            let allLevels = visualizer.levels
            let levels: [Float]
            if let edge {
                let bandCount = allLevels.count / 4
                levels = Array(allLevels[(edge * bandCount)..<((edge + 1) * bandCount)])
            } else {
                levels = allLevels
            }
            let spacing: CGFloat = compact ? 5 : 7
            let count = min(levels.count, max(1, Int(size.width / spacing)))
            let step = size.width / CGFloat(count)
            var bars = Path()
            for index in 0..<count {
                let start = index * levels.count / count
                let end = (index + 1) * levels.count / count
                let level = levels[start..<end].max() ?? 0
                let position = (Double(index) + 0.5) / Double(count)
                let envelope = edge == nil ? pow(sin(.pi * position), 0.60) : 1
                let height = min(size.height, max(compact ? 1 : 2, size.height * CGFloat(level) * envelope))
                let width = compact ? min(2, step * 0.44) : min(15, step * 0.73)
                bars.addRect(CGRect(x: (CGFloat(index) + 0.5) * step - width / 2,
                                   y: (size.height - height) / (edge == nil ? 2 : 1),
                                   width: width, height: height))
            }
            let opacity = levels.contains(where: { $0 > 0.01 }) ? 1.0 : 0.30
            context.fill(bars, with: .linearGradient(Gradient(colors: colors.map { $0.opacity(opacity) }),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
        }
        .accessibilityHidden(true)
    }
}
