import Accelerate
import AppKit
import CoreMedia
import OSLog
import ScreenCaptureKit
import SwiftUI

@MainActor
final class AudioVisualizer: ObservableObject {
    enum State { case off, starting, listening, unavailable }

    @Published private(set) var state: State = .off
    @Published private(set) var levels = Array(repeating: Float(0), count: AudioSpectrum.bandCount)
    @Published private(set) var lastBeat: Date?
    @Published private(set) var motionFeatures = WallpaperAudioFeatures()
    private let demo: Bool
    private var capture: SCStream?
    private var receiver: SpectrumReceiver?
    private var audioTap: SystemAudioTap?
    private var runID: UUID?
    private var silenceTask: Task<Void, Never>?
    private var lastSample: ContinuousClock.Instant?
    private var beatDetector = BeatDetector()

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
        lastBeat = nil
        motionFeatures = WallpaperAudioFeatures()
        beatDetector = BeatDetector()
        state = .off
        levels = Self.silence
        if let capture { capture.stopCapture(completionHandler: nil) }
        capture = nil
        receiver = nil
        audioTap?.stop()
        audioTap = nil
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
        let deliver: @Sendable ([Float]) -> Void = { [weak self] values in
            Task { @MainActor in self?.receive(values, id: id) }
        }
        do {
            if #available(macOS 14.2, *) {
                let tap = try await SystemAudioTap.start(levels: deliver)
                guard runID == id else { tap.stop(); return }
                audioTap = tap
                beginListening()
                return
            }
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard runID == id else { return }
            guard let display = content.displays.first,
                  let receiver = SpectrumReceiver(
                    levels: deliver,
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
            beginListening()
        } catch {
            Self.logger.error("System audio could not start: \(String(describing: error), privacy: .public)")
            fail(id: id)
        }
    }

    private func beginListening() {
        state = .listening
        silenceTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled, let self else { return }
                if let lastSample, lastSample.duration(to: .now) > .milliseconds(300) {
                    levels = Self.silence
                        motionFeatures = WallpaperAudioFeatures()
                    self.lastSample = nil
                }
            }
        }
    }

    private func receive(_ values: [Float], id: UUID) {
        guard runID == id else { return }
        lastSample = .now
        let now = Date.now
        if beatDetector.update(values, at: now) { lastBeat = now }
        motionFeatures = motionFeatures.following(values)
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
    private static let logger = Logger(subsystem: "io.github.elytrx.fluentflyout", category: "system-audio")
}

struct WallpaperAudioFeatures {
    var bass = 0.0
    var mids = 0.0
    var treble = 0.0
    var melody = 0.0

    var overall: Double { (bass + mids + treble) / 3 }

    func following(_ values: [Float]) -> Self {
        guard values.count >= 80 else { return self }
        func mean(_ range: Range<Int>) -> Double {
            Double(values[range].reduce(0, +)) / Double(range.count)
        }
        let middle = mean(24..<55)
        // Follow a prominent midrange pitch in the mix and smooth its motion across frames.
        let peak = (24..<57).max { a, b in prominence(values, at: a) < prominence(values, at: b) } ?? 24
        let weight = min(1, max(middle * 2.6, Double(values[peak]) * 0.55))
        let contour = values[peak] > 0.06 ? (Double(peak - 24) / 32 - 0.5) * weight : 0
        return Self(bass: bass * 0.65 + mean(0..<24) * 0.35,
                    mids: mids * 0.65 + middle * 0.35,
                    treble: treble * 0.65 + mean(55..<80) * 0.35,
                    melody: melody * 0.86 + contour * 0.14)
    }

    private func prominence(_ values: [Float], at index: Int) -> Float {
        let local = (values[index - 2] + values[index + 2]) / 2
        return values[index] - 0.58 * local - Float(index - 24) * 0.003
    }
}

// Positive spectral flux catches bass and percussion attacks without pulsing on a sustained note.
struct BeatDetector {
    private var previous: [Float] = []
    private var average: Float = 0
    private var lastHit = Date.distantPast

    mutating func update(_ levels: [Float], at time: Date) -> Bool {
        let lowBands = levels.prefix(38)
        defer { previous = Array(lowBands) }
        guard previous.count == lowBands.count, !lowBands.isEmpty else { return false }
        var flux: Float = 0
        for (index, levels) in zip(lowBands, previous).enumerated() {
            flux += max(0, levels.0 - levels.1) * (index < 22 ? 1 : 0.45)
        }
        flux /= Float(lowBands.count)
        let threshold = max(0.018, average * 2.2)
        average = average * 0.92 + flux * 0.08
        guard flux > threshold, time.timeIntervalSince(lastHit) >= 0.22 else { return false }
        lastHit = time
        return true
    }
}

private final class SpectrumReceiver: NSObject, SCStreamOutput, SCStreamDelegate {
    let queue = DispatchQueue(label: "io.github.elytrx.fluentflyout.audio")
    private let accumulator: SpectrumAccumulator
    private let stopped: @Sendable () -> Void

    init?(levels: @escaping @Sendable ([Float]) -> Void, stopped: @escaping @Sendable () -> Void) {
        guard let accumulator = SpectrumAccumulator(levels: levels) else { return nil }
        self.accumulator = accumulator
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
            guard let audio = list.first else { return }
            accumulator.append(audio, rate: format.mSampleRate)
        }
    }
}

// Each accumulator is driven by a single serial capture queue.
final class SpectrumAccumulator {
    private let spectrum: AudioSpectrum
    private let levels: @Sendable ([Float]) -> Void
    private var samples: [Float] = []

    init?(levels: @escaping @Sendable ([Float]) -> Void) {
        guard let spectrum = AudioSpectrum() else { return nil }
        self.spectrum = spectrum
        self.levels = levels
        samples.reserveCapacity(AudioSpectrum.frameCount * 2)
    }

    func append(_ buffer: AudioBuffer, rate: Double) {
        let channels = Int(buffer.mNumberChannels)
        guard channels > 0, let data = buffer.mData else { return }
        let frames = Int(buffer.mDataByteSize) / (MemoryLayout<Float>.stride * channels)
        let values = data.assumingMemoryBound(to: Float.self)
        let size = AudioSpectrum.frameCount
        let start = max(0, frames - size)
        if channels == 1 {
            samples.append(contentsOf: UnsafeBufferPointer(start: values + start, count: frames - start))
        } else {
            for frame in start..<frames {
                let offset = frame * channels
                let sum = (0..<channels).reduce(Float(0)) { $0 + values[offset + $1] }
                samples.append(sum / Float(channels))
            }
        }
        if samples.count >= size {
            levels(spectrum.measure(Array(samples.suffix(size)), rate: rate))
            samples.removeFirst(samples.count - size / 2)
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
        VStack(alignment: .leading, spacing: 5) {
            if #available(macOS 14.2, *) {
                Text("Can’t start system audio. Check audio access for the Desktop copy of Flow, then retry.")
            } else {
                Text("Allow Screen & System Audio Recording for Flow, then retry.")
            }
            Button("Open Audio Privacy Settings") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                    NSWorkspace.shared.open(url)
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }
}

struct SpectrumView: View {
    @ObservedObject var visualizer: AudioVisualizer
    let colors: [Color]
    var compact = false
    var edge: Int?
    var thickness: Double?
    var roundness: Double = 0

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
                let fraction = thickness ?? (compact ? 0.44 : 0.73)
                let width = min(compact ? 5 : 18, step * fraction)
                let rect = CGRect(x: (CGFloat(index) + 0.5) * step - width / 2,
                                  y: (size.height - height) / (edge == nil ? 2 : 1),
                                  width: width, height: height)
                bars.addPath(Path(roundedRect: rect, cornerRadius: min(width, height) * roundness / 2))
            }
            let opacity = levels.contains(where: { $0 > 0.01 }) ? 1.0 : 0.30
            let gradient = GraphicsContext.Shading.linearGradient(
                Gradient(colors: colors.map { $0.opacity(opacity) }), startPoint: .zero,
                endPoint: CGPoint(x: size.width, y: 0))
            if edge != nil {
                context.drawLayer { layer in
                    layer.addFilter(.shadow(color: .black.opacity(0.85), radius: 4, x: 0, y: 0))
                    layer.fill(bars, with: gradient)
                }
            } else {
                context.fill(bars, with: gradient)
            }
        }
        .accessibilityHidden(true)
    }
}
