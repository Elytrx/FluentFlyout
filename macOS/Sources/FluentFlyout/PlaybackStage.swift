import SwiftUI

enum SpectrumPalette: String, CaseIterable {
    case album = "Album Cover"
    case track = "Track Colors"
    case rainbow = "Rainbow"
}

enum PlaybackLayout: String, CaseIterable {
    case spectrum = "Spectrum"
    case artwork = "Album Cover & Edges"
    case vinyl = "Spinning Vinyl"
    case circle = "Audio Circle"

    var label: String { self == .artwork ? "Album Cover" : rawValue }
}

enum ArtworkEffect: String, CaseIterable {
    case spectrum = "Sound Visualizer"
    case progress = "Progress Ring"
}

struct PlaybackStage: View {
    @ObservedObject var model: FlyoutModel
    let layout: PlaybackLayout
    var compact = false

    var body: some View {
        GeometryReader { geometry in
            let available = min(geometry.size.width, geometry.size.height)
            let colors = model.spectrumColors

            ZStack {
                switch layout {
                case .spectrum:
                    SpectrumView(visualizer: model.visualizer, colors: colors)
                        .padding(.horizontal, geometry.size.width * 0.035)
                        .padding(.vertical, geometry.size.height * 0.08)
                case .circle:
                    AudioCircleView(visualizer: model.visualizer, colors: colors, compact: compact)
                case .artwork, .vinyl:
                    let isVinyl = layout == .vinyl
                    let effect = isVinyl ? model.vinylEffect : model.albumEffect
                    let size = min(isVinyl ? 560 : 480, available * (effect == .spectrum ? 0.70 : 0.88))
                    let accent = model.albumPalette.first ?? colors[0]
                    ZStack {
                        if isVinyl {
                            VinylRecord(artwork: model.artwork, accent: accent, playing: model.track?.isPlaying == true)
                        } else if compact && model.artwork == nil {
                            Image(systemName: "music.note")
                                .font(.system(size: max(12, size * 0.32)))
                                .accessibilityHidden(true)
                        } else {
                            ArtworkTile(artwork: model.artwork, size: size, accent: accent,
                                        cornerRadius: size / 2 * model.albumRoundness)
                                .accessibilityLabel("Album cover")
                        }
                    }
                    .frame(width: size, height: size)
                    .overlay {
                        if effect == .spectrum {
                            artworkSpectrum(size: size, isVinyl: isVinyl, colors: colors)
                        } else {
                            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: model.track?.isPlaying != true)) { tick in
                                ArtworkProgressRing(fraction: model.playbackProgress(at: tick.date),
                                                    accent: accent, circular: isVinyl || model.albumRoundness == 1,
                                                    cornerRadius: isVinyl ? nil : size / 2 * model.albumRoundness)
                            }
                            .padding(-min(5, available * 0.028))
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func artworkSpectrum(size: CGFloat, isVinyl: Bool, colors: [Color]) -> some View {
        let depth = min(86, size * 0.16)
        let gap = min(6, size * 0.028)
        let corner = isVinyl ? size / 2 : size / 2 * model.albumRoundness
        RadialSpectrumView(visualizer: model.visualizer, colors: colors, halfSize: size / 2, gap: gap,
                           corner: corner, depth: depth, compact: compact,
                           thickness: model.visualizerThickness, roundness: model.visualizerRoundness)
            .padding(-(depth + gap))
    }
}

struct VinylRecord: View {
    let artwork: NSImage?
    let accent: Color
    let playing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var spinStart: Date?
    @State private var stoppedAngle = 0.0

    var body: some View {
        GeometryReader { geometry in
            let diameter = geometry.size.width
            ZStack {
                Circle().fill(.linearGradient(
                    colors: [Color(white: 0.16), Color(white: 0.035), Color(white: 0.11)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                Canvas { context, size in
                    let center = size.width / 2
                    for groove in 0..<32 {
                        let radius = center * (0.65 + Double(groove) * 0.0105)
                        let rect = CGRect(x: center - radius, y: center - radius,
                                          width: radius * 2, height: radius * 2)
                        context.stroke(Path(ellipseIn: rect),
                                       with: .color(.white.opacity(groove.isMultiple(of: 5) ? 0.14 : 0.055)))
                    }
                }
                TimelineView(.animation(minimumInterval: reduceMotion ? 1 : 1.0 / 24, paused: !playing)) { timeline in
                    ZStack {
                        ZStack {
                            ArtworkTile(artwork: artwork, size: diameter * 0.62, accent: accent)
                                .clipShape(Circle())
                            Circle()
                                .fill(accent)
                                .frame(width: diameter * 0.012, height: diameter * 0.012)
                                .offset(y: diameter * 0.275)
                        }
                        .rotationEffect(.degrees(angle(at: timeline.date)))
                    }
                }
                Circle().fill(.black).frame(width: diameter * 0.023, height: diameter * 0.023)
            }
            .overlay { Circle().strokeBorder(.white.opacity(0.14)) }
        }
        .onAppear { updateSpin() }
        .onChange(of: playing) { _ in updateSpin() }
        .onChange(of: reduceMotion) { _ in updateSpin() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Vinyl record")
    }

    private func angle(at date: Date) -> Double {
        guard let spinStart else { return stoppedAngle }
        return (stoppedAngle + max(0, date.timeIntervalSince(spinStart)) * 24).truncatingRemainder(dividingBy: 360)
    }

    private func updateSpin() {
        if playing && !reduceMotion {
            if spinStart == nil { spinStart = .now }
        } else {
            stoppedAngle = angle(at: .now)
            spinStart = nil
        }
    }
}

struct ArtworkProgressRing: View {
    let fraction: Double
    let accent: Color
    var circular = true
    var cornerRadius: CGFloat?

    var body: some View {
        ArtworkOutline(circular: circular, cornerRadius: cornerRadius)
            .trim(from: 0, to: fraction)
            .stroke(
                AngularGradient(colors: [accent, accent.opacity(0.70), .white.opacity(0.88), accent],
                                center: .center),
                style: StrokeStyle(lineWidth: 2, lineCap: .round)
            )
            .shadow(color: accent.opacity(0.6), radius: 4)
            .opacity(fraction > 0 ? 1 : 0)
            .accessibilityLabel("Song progress")
            .accessibilityValue(fraction.formatted(.percent.precision(.fractionLength(0))))
    }
}

private struct ArtworkOutline: Shape {
    let circular: Bool
    let cornerRadius: CGFloat?

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if circular {
            path.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                        startAngle: .degrees(-90), endAngle: .degrees(270), clockwise: false)
        } else {
            let radius = min(rect.width / 2, cornerRadius ?? min(16, rect.width * 0.12))
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY),
                        tangent2End: CGPoint(x: rect.maxX, y: rect.maxY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY),
                        tangent2End: CGPoint(x: rect.minX, y: rect.maxY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY),
                        tangent2End: CGPoint(x: rect.minX, y: rect.minY), radius: radius)
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY),
                        tangent2End: CGPoint(x: rect.midX, y: rect.minY), radius: radius)
            path.addLine(to: CGPoint(x: rect.midX, y: rect.minY))
        }
        return path
    }
}

private struct RadialSpectrumView: View {
    @ObservedObject var visualizer: AudioVisualizer
    let colors: [Color]
    let halfSize: CGFloat
    let gap: CGFloat
    let corner: CGFloat
    let depth: CGFloat
    let compact: Bool
    let thickness: Double
    let roundness: Double

    var body: some View {
        Canvas { context, size in
            let levels = visualizer.levels
            let count = compact ? levels.count / 2 : levels.count
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let width = min(compact ? 6 : 16, (halfSize + gap) * 2 * .pi / CGFloat(count) * thickness)
            var bars = Path()
            for index in 0..<count {
                let level = compact ? max(levels[index * 2], levels[index * 2 + 1]) : levels[index]
                let angle = Double(index) * 2 * Double.pi / Double(count) - Double.pi / 2
                let edge = ArtworkBoundary.sample(angle: angle, halfSize: halfSize, corner: corner)
                let x = center.x + edge.point.x + edge.normal.dx * gap
                let y = center.y + edge.point.y + edge.normal.dy * gap
                let bar = CGRect(x: 0, y: -width / 2, width: max(1, depth * CGFloat(level)), height: width)
                let transform = CGAffineTransform(translationX: x, y: y).rotated(by: atan2(edge.normal.dy, edge.normal.dx))
                let shape = Path(roundedRect: bar, cornerRadius: min(bar.width, bar.height) * roundness / 2)
                bars.addPath(shape, transform: transform)
            }
            let opacity = levels.contains { $0 > 0.01 } ? 1.0 : 0.30
            context.fill(bars, with: .conicGradient(Gradient(colors: (colors + colors.prefix(1)).map {
                $0.opacity(opacity)
            }), center: center))
        }
        .accessibilityHidden(true)
    }
}

enum ArtworkBoundary {
    // Intersect the ray with a rounded square; return the outward normal so the bars hug the curve.
    static func sample(angle: Double, halfSize: CGFloat, corner: CGFloat) -> (point: CGPoint, normal: CGVector) {
        let dx = cos(angle)
        let dy = sin(angle)
        let x = abs(dx)
        let y = abs(dy)
        if corner >= halfSize {
            return (CGPoint(x: dx * halfSize, y: dy * halfSize), CGVector(dx: dx, dy: dy))
        }
        let box = halfSize / max(x, y)
        let inner = halfSize - corner
        if box * min(x, y) <= inner {
            let normal = x >= y ? CGVector(dx: dx < 0 ? -1 : 1, dy: 0) : CGVector(dx: 0, dy: dy < 0 ? -1 : 1)
            return (CGPoint(x: dx * box, y: dy * box), normal)
        }
        let projection = inner * (x + y)
        let delta = inner * (x - y)
        let radius = projection + sqrt(max(0, corner * corner - delta * delta))
        let normal = CGVector(dx: (x * radius - inner) / corner * (dx < 0 ? -1 : 1),
                              dy: (y * radius - inner) / corner * (dy < 0 ? -1 : 1))
        return (CGPoint(x: dx * radius, y: dy * radius), normal)
    }
}
