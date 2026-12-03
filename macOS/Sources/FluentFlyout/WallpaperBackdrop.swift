import AppKit
import Combine
import SwiftUI

enum WallpaperStyle: String, CaseIterable {
    case album = "Album Ribbons"
    case neon = "Neon Waves"
    case silk = "Pastel Silk"
    case hills = "Twilight Hills"
    case gel = "Chromatic Gel"
    case ripple = "Pastel Ripples"
    case starfield = "Starfield Flight"
    case rain = "Rain on Glass"
    case atlas = "Contour Atlas"
    case prism = "Prism Kaleidoscope"
    case tiles = "Kinetic Tiles"
    case lanterns = "Sky Lanterns"
    case grainOrbs = "Grain Orbs"
    case cloudRibbons = "Cloud Ribbons"
    case thermalFlow = "Thermal Flow"
    case sunlitMeadow = "Sunlit Meadow"
    case forestCitadel = "Forest Citadel"
    case starlitCauseway = "Starlit Causeway"
    case neonMesh = "Neon Mesh"
    case liquidChrome = "Liquid Chrome"
    case prismFolds = "Prism Folds"
    case glassMeadow = "Glass Meadow"
    case glassStars = "Glass Stars"

    var artwork: WallpaperArtwork? {
        switch self {
        case .grainOrbs: return .grainOrbs
        case .cloudRibbons: return .cloudRibbons
        case .thermalFlow: return .thermalFlow
        case .sunlitMeadow: return .sunlitMeadow
        case .forestCitadel: return .forestCitadel
        case .starlitCauseway: return .starlitCauseway
        case .neonMesh: return .neonMesh
        case .liquidChrome: return .liquidChrome
        case .prismFolds: return .prismFolds
        case .glassMeadow: return .glassMeadow
        case .glassStars: return .glassStars
        default: return nil
        }
    }

    var isAnimated: Bool { artwork?.isAnimated ?? true }
}

enum WallpaperColor {
    static func decode(_ value: String?) -> Color? {
        guard let value, value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        return Color(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
                     blue: Double(rgb & 255) / 255)
    }

    static func encode(_ color: Color) -> String? {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return nil }
        let components = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
        guard components.allSatisfy(\.isFinite) else { return nil }
        return components.map { String(format: "%02X", Int((min(1, max(0, $0)) * 255).rounded())) }.joined()
    }
}

struct ConfiguredWallpaper: View {
    @ObservedObject var model: FlyoutModel
    let style: WallpaperStyle

    var body: some View {
        WallpaperBackdrop(style: style, albumColors: model.wallpaperMatchesSong ? model.wallpaperSongColors : [],
                          primary: WallpaperColor.decode(model.wallpaperPrimary),
                          secondary: WallpaperColor.decode(model.wallpaperSecondary),
                          visualizer: model.wallpaperRespondsToMusic(style) ? model.visualizer : nil,
                          reaction: model.wallpaperReaction, sensitivity: model.wallpaperSensitivity,
                          speed: model.wallpaperSpeed)
    }
}

struct WallpaperMotionClock {
    static let speedRange = 0.0...3.0
    private(set) var speed: Double
    private var origin: Date
    private var offset: TimeInterval = 0

    init(speed: Double = 1, at date: Date = .now) {
        self.speed = Self.clampedSpeed(speed)
        self.origin = date
    }

    static func clampedSpeed(_ value: Double) -> Double {
        guard value.isFinite else { return 1 }
        return min(speedRange.upperBound, max(speedRange.lowerBound, value))
    }

    mutating func setSpeed(_ value: Double, at date: Date = .now) {
        let next = Self.clampedSpeed(value)
        guard next != speed else { return }
        offset = elapsed(at: date)
        origin = date
        speed = next
    }

    func elapsed(at date: Date) -> TimeInterval {
        offset + max(0, date.timeIntervalSince(origin)) * speed
    }

    func phase(at date: Date, period: TimeInterval = 64) -> Double {
        elapsed(at: date).truncatingRemainder(dividingBy: period) * 2 * .pi / period
    }
}

enum WallpaperBeat {
    static func amount(since beat: Date?, at date: Date) -> Double {
        guard let beat else { return 0 }
        let age = max(0, date.timeIntervalSince(beat))
        return age < 0.65 ? exp(-8 * age) : 0
    }
}

enum WallpaperReaction: String, CaseIterable {
    case beat = "Beat"
    case bass = "Bass"
    case mids = "Midrange"
    case treble = "Treble"
    case overall = "Overall Sound"
    case melody = "Melody Flow"

    func offset(features: WallpaperAudioFeatures, beat: Double) -> Double {
        switch self {
        case .beat: return beat
        case .bass: return features.bass
        case .mids: return features.mids
        case .treble: return features.treble
        case .overall: return features.overall
        case .melody: return features.melody * 1.6
        }
    }
}

struct WallpaperBackdrop: View {
    let style: WallpaperStyle
    let albumColors: [Color]
    var primary: Color?
    var secondary: Color?
    var visualizer: AudioVisualizer?
    var reaction: WallpaperReaction = .beat
    var sensitivity: Double = 1
    var speed: Double = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = WallpaperMotionClock(speed: 0)
    @State private var lastBeat: Date?
    @State private var audio = WallpaperAudioFeatures()

    var body: some View {
        Group {
            if let artwork = style.artwork, !artwork.isAnimated {
                ArtworkWallpaper(artwork: artwork, phase: 0, movement: 0,
                                 primary: palette.primary, secondary: palette.secondary)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 24, paused: activeSpeed == 0)) { timeline in
                    // A paused timeline can retain an older date while the setting changes.
                    let date = activeSpeed == 0 ? Date.now : timeline.date
                    let movement = motion(at: date)
                    let phase = clock.phase(at: date, period: style == .album ? 48 : 64)
                    if style == .album {
                        let colors = albumColors.isEmpty && (primary != nil || secondary != nil)
                            ? [primary ?? .cyan, secondary ?? .indigo] : albumColors
                        AlbumBackdrop(colors: colors, phase: phase + movement * 0.48)
                    } else if let artwork = style.artwork {
                        ArtworkWallpaper(artwork: artwork, phase: phase, movement: movement,
                                         primary: palette.primary, secondary: palette.secondary)
                    } else {
                        Canvas { context, size in
                            drawFrame(context, size: size, phase: phase, movement: movement)
                        }
                        .scaleEffect(1 + abs(movement) * 0.045)
                        .clipped()
                    }
                }
            }
        }
        .onAppear { clock.setSpeed(activeSpeed) }
        .onChange(of: activeSpeed) { clock.setSpeed($0) }
        .onReceive(visualizer?.$lastBeat.eraseToAnyPublisher() ?? Just<Date?>(nil).eraseToAnyPublisher()) { lastBeat = $0 }
        .onReceive(audioPublisher) { audio = $0 }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var activeSpeed: Double {
        reduceMotion || !style.isAnimated ? 0 : WallpaperMotionClock.clampedSpeed(speed)
    }

    private var audioPublisher: AnyPublisher<WallpaperAudioFeatures, Never> {
        if reaction != .beat, let visualizer { return visualizer.$motionFeatures.eraseToAnyPublisher() }
        return Just(WallpaperAudioFeatures()).eraseToAnyPublisher()
    }

    private func motion(at date: Date) -> Double {
        guard activeSpeed > 0, visualizer != nil else { return 0 }
        let amount = reaction.offset(features: audio, beat: WallpaperBeat.amount(since: lastBeat, at: date))
        return amount * sensitivity
    }

    func drawFrame(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        guard size.width > 0, size.height > 0 else { return }
        let reactingPhase = phase + movement * 0.42
        switch style {
        case .neon: neon(context, size: size, phase: reactingPhase)
        case .silk: silk(context, size: size, phase: reactingPhase)
        case .hills: hills(context, size: size, phase: reactingPhase)
        case .gel: gel(context, size: size, phase: reactingPhase)
        case .ripple: ripples(context, size: size, phase: reactingPhase)
        case .starfield: starfield(context, size: size, phase: phase, movement: movement)
        case .rain: rain(context, size: size, phase: phase, movement: movement)
        case .atlas: atlas(context, size: size, phase: phase, movement: movement)
        case .prism: prism(context, size: size, phase: phase, movement: movement)
        case .tiles: tiles(context, size: size, phase: phase, movement: movement)
        case .lanterns: lanterns(context, size: size, phase: phase, movement: movement)
        case .album, .grainOrbs, .cloudRibbons, .thermalFlow, .sunlitMeadow, .forestCitadel,
             .starlitCauseway, .neonMesh, .liquidChrome, .prismFolds, .glassMeadow, .glassStars: break
        }
    }

    private var palette: (primary: Color?, secondary: Color?) {
        let first = albumColors.first ?? primary
        let second = albumColors.isEmpty ? secondary ?? first : albumColors.dropFirst().first ?? first
        return (first, second)
    }

    // Keep each preset's shadows and highlights when recoloring its shapes.
    func tint(_ original: Color, secondary useSecondary: Bool = false) -> Color {
        guard let selected = useSecondary ? palette.secondary : palette.primary,
              let base = NSColor(original).usingColorSpace(.deviceRGB),
              let custom = NSColor(selected).usingColorSpace(.deviceRGB) else { return original }
        return Color(hue: custom.hueComponent,
                     saturation: min(1, base.saturationComponent * (0.28 + 0.82 * custom.saturationComponent)),
                     brightness: min(1, base.brightnessComponent * (0.52 + 0.60 * custom.brightnessComponent)))
    }
    private func neon(_ context: GraphicsContext, size: CGSize, phase: Double) {
        let bounds = Path(CGRect(origin: .zero, size: size))
        let ink = tint(Color(red: 0.041, green: 0.010, blue: 0.13))
        let purple = tint(Color(red: 0.44, green: 0.04, blue: 0.94))
        let violet = tint(Color(red: 0.63, green: 0.14, blue: 1))
        let pink = tint(Color(red: 0.99, green: 0.15, blue: 0.83), secondary: true)
        context.fill(bounds, with: .linearGradient(Gradient(colors: [ink, purple.opacity(0.8), ink]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
        context.fill(bounds, with: .radialGradient(Gradient(colors: [purple.opacity(0.78), .clear]),
            center: CGPoint(x: size.width * 0.57, y: size.height * 0.48), startRadius: 10, endRadius: size.width * 0.68))

        let waves = (0..<9).map { index in
            let points = (0...84).map { step -> CGPoint in
                let y = Double(step) / 80 - 0.025
                let lane = (Double(index) + 0.2) / 8
                let x = lane + 0.105 * sin(y * 7.4 + phase + lane * 2.7)
                    + 0.041 * sin(y * 16.0 - phase + lane * 5.2) + 0.08 * (y - 0.5)
                return CGPoint(x: x * size.width, y: y * size.height)
            }
            return openPath(points)
        }
        let scale = min(size.width, size.height)
        context.drawLayer { glow in
            for (index, wave) in waves.enumerated() {
                let color = index.isMultiple(of: 3) ? pink : violet
                let shading = GraphicsContext.Shading.linearGradient(
                    Gradient(colors: [color.opacity(0.07), color, color.opacity(0.77), color.opacity(0.10)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height))
                glow.stroke(wave, with: shading, style: StrokeStyle(lineWidth: scale * 0.084, lineJoin: .round))
            }
        }
        // Wide translucent strokes on both sides of each core keep the waves soft at any resolution.
        context.drawLayer { cores in
            cores.addFilter(.blur(radius: scale * 0.018))
            for (index, wave) in waves.enumerated() {
                cores.stroke(wave, with: .color(index.isMultiple(of: 3) ? pink : purple),
                             style: StrokeStyle(lineWidth: scale * 0.063, lineJoin: .round))
            }
        }
        context.fill(bounds, with: .linearGradient(Gradient(colors: [ink.opacity(0.70), .clear, .clear, ink.opacity(0.73)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
    }

    private func silk(_ context: GraphicsContext, size: CGSize, phase: Double) {
        let bounds = Path(CGRect(origin: .zero, size: size))
        let peach = tint(Color(red: 1, green: 0.57, blue: 0.33), secondary: true)
        let rose = tint(Color(red: 0.84, green: 0.33, blue: 0.60))
        let pink = tint(Color(red: 1, green: 0.72, blue: 0.81))
        let cream = tint(Color(red: 1, green: 0.98, blue: 0.72), secondary: true)
        let mist = tint(Color(red: 0.69, green: 0.88, blue: 0.93), secondary: true)
        let shade = tint(Color(red: 0.43, green: 0.42, blue: 0.66))
        context.fill(bounds, with: .linearGradient(Gradient(colors: [rose, pink, cream, peach]),
            startPoint: CGPoint(x: 0, y: size.height * 0.62),
            endPoint: CGPoint(x: size.width, y: size.height * 0.28)))
        context.fill(bounds, with: .radialGradient(Gradient(colors: [mist, mist.opacity(0.68), .clear]),
            center: CGPoint(x: size.width * 0.02, y: size.height * 0.95),
            startRadius: 0, endRadius: size.width * 0.63))

        let fabrics = [pink, cream, mist, peach, pink, mist, cream]
        for (index, fabric) in fabrics.enumerated() {
            let layer = Double(index)
            let baseline = -0.21 + layer * 0.18
            var upper: [CGPoint] = []
            var lower: [CGPoint] = []
            for step in 0...88 {
                let x = Double(step) / 84 - 0.025
                let twist = x * 7.7 + phase + layer * 0.61
                let y = baseline + 0.31 * x + 0.17 * sin(twist) + 0.078 * sin(x * 16.5 - phase + layer * 0.75)
                let fold = 0.17 + 0.16 * pow(abs(cos(twist + 0.42)), 2)
                upper.append(CGPoint(x: x * size.width, y: y * size.height))
                lower.append(CGPoint(x: x * size.width, y: (y + fold) * size.height))
            }
            var cloth = openPath(upper)
            for point in lower.reversed() { cloth.addLine(to: point) }
            cloth.closeSubpath()
            let shadow = index.isMultiple(of: 2) ? rose : shade
            context.fill(cloth, with: .linearGradient(Gradient(colors: [
                .white.opacity(0.78), fabric.opacity(0.85), shadow.opacity(0.52), fabric.opacity(0.30)
            ]), startPoint: CGPoint(x: size.width * 0.70, y: size.height * max(0, baseline)),
                endPoint: CGPoint(x: size.width * 0.22, y: size.height * (baseline + 0.58))))
            context.stroke(openPath(upper), with: .linearGradient(Gradient(colors: [
                .clear, .white.opacity(0.26), .white.opacity(0.58), .clear
            ]), startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height * 0.3)), lineWidth: 1.3)
        }
    }

    private func hills(_ context: GraphicsContext, size: CGSize, phase: Double) {
        let bounds = Path(CGRect(origin: .zero, size: size))
        let dusk = tint(Color(red: 0.17, green: 0.15, blue: 0.49))
        let pink = tint(Color(red: 0.98, green: 0.58, blue: 0.74), secondary: true)
        let blue = tint(Color(red: 0.27, green: 0.53, blue: 0.91))
        let horizon = tint(Color(red: 1, green: 0.82, blue: 0.90), secondary: true)
        context.fill(bounds, with: .linearGradient(Gradient(colors: [dusk, blue, horizon, pink]),
            startPoint: CGPoint(x: size.width * 0.85, y: 0),
            endPoint: CGPoint(x: size.width * 0.25, y: size.height)))
        context.fill(bounds, with: .radialGradient(Gradient(colors: [horizon, pink.opacity(0.68), .clear]),
            center: CGPoint(x: size.width * (0.28 + 0.11 * sin(phase)), y: size.height * 0.56),
            startRadius: 0, endRadius: size.width * 0.69))

        let ridges = [
            Color(red: 0.94, green: 0.57, blue: 0.78),
            Color(red: 0.84, green: 0.43, blue: 0.75),
            Color(red: 0.65, green: 0.34, blue: 0.72),
            Color(red: 0.40, green: 0.31, blue: 0.71),
            Color(red: 0.25, green: 0.37, blue: 0.75)
        ]
        for (index, base) in ridges.enumerated() {
            let ridge = tint(base, secondary: index < 2)
            let layer = Double(index)
            let crest = (0...92).map { step -> CGPoint in
                let x = Double(step) / 92
                let drift = x * (6.7 + layer * 0.41) + layer * 0.66 + phase
                let y = 0.70 + layer * 0.054 - x * (0.11 - layer * 0.020)
                    + 0.040 * sin(drift) + 0.021 * cos(x * 16 - phase + layer)
                return CGPoint(x: size.width * x, y: size.height * y)
            }
            var land = openPath(crest)
            land.addLine(to: CGPoint(x: size.width, y: size.height))
            land.addLine(to: CGPoint(x: 0, y: size.height))
            land.closeSubpath()
            context.fill(land, with: .linearGradient(Gradient(colors: [ridge.opacity(0.84), ridge, dusk]),
                startPoint: CGPoint(x: size.width * 0.25, y: size.height * (0.59 + layer * 0.045)),
                endPoint: CGPoint(x: size.width * 0.72, y: size.height * 1.02)))
            context.stroke(openPath(crest), with: .color(horizon.opacity(0.17)), lineWidth: 0.85)
        }
    }

    private func gel(_ context: GraphicsContext, size: CGSize, phase: Double) {
        let bounds = Path(CGRect(origin: .zero, size: size))
        let blue = tint(Color(red: 0.25, green: 0.24, blue: 0.99))
        let violet = tint(Color(red: 0.53, green: 0.13, blue: 0.85))
        let hot = tint(Color(red: 1, green: 0.27, blue: 0.57), secondary: true)
        let rim = tint(Color(red: 0.21, green: 0.86, blue: 0.80), secondary: true)
        let shine = tint(Color(red: 1, green: 0.89, blue: 0.81), secondary: true)
        context.fill(bounds, with: .linearGradient(Gradient(colors: [blue, violet]),
            startPoint: CGPoint(x: 0, y: size.height), endPoint: CGPoint(x: size.width, y: 0)))
        let forms: [(Double, Double, Double, Double)] = [
            (0.03, -0.16, 0.54, 0.66), (0.99, 0.09, 0.24, 0.39),
            (0.33, 0.24, 0.049, 0.086), (0.87, 0.59, 0.105, 0.16),
            (0.11, 0.89, 0.16, 0.26), (0.87, 1.25, 0.49, 0.50)
        ]
        for (index, form) in forms.enumerated() {
            let drift = phase + Double(index) * 0.92
            let center = CGPoint(x: (form.0 + 0.035 * sin(drift)) * size.width,
                                 y: (form.1 + 0.042 * cos(drift)) * size.height)
            let rx = form.2 * size.width
            let ry = form.3 * size.height
            let shape = fluidOutline(center: center, rx: rx, ry: ry, phase: drift, stretch: index.isMultiple(of: 5) ? 0.29 : 0.13)
            context.fill(shape, with: .linearGradient(Gradient(colors: [hot, hot, violet, rim]),
                startPoint: CGPoint(x: center.x - rx * 0.56, y: center.y - ry * 0.73),
                endPoint: CGPoint(x: center.x + rx, y: center.y + ry * 0.44)))
            context.drawLayer { gleam in
                gleam.clip(to: shape)
                gleam.fill(bounds, with: .radialGradient(Gradient(colors: [shine, shine.opacity(0.6), .clear]),
                    center: CGPoint(x: center.x + rx * 0.31, y: center.y - ry * 0.47),
                    startRadius: 0, endRadius: max(rx, ry) * 0.82))
            }
        }
    }

    private func ripples(_ context: GraphicsContext, size: CGSize, phase: Double) {
        let bounds = Path(CGRect(origin: .zero, size: size))
        let ivory = tint(Color(red: 0.99, green: 0.91, blue: 0.77), secondary: true)
        let coral = tint(Color(red: 0.96, green: 0.62, blue: 0.55), secondary: true)
        let rose = tint(Color(red: 0.89, green: 0.62, blue: 0.78), secondary: true)
        let lavender = tint(Color(red: 0.60, green: 0.51, blue: 0.82))
        let blue = tint(Color(red: 0.36, green: 0.43, blue: 0.79))
        let center = CGPoint(x: size.width * (0.66 + 0.035 * sin(phase)),
                             y: size.height * (0.61 + 0.036 * cos(phase)))
        context.fill(bounds, with: .linearGradient(Gradient(colors: [ivory, coral, rose, lavender, blue]),
            startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height * 0.76)))
        let base = min(size.width, size.height)
        for index in 0..<4 {
            let step = Double(index)
            let radius = base * (1.00 - step * 0.218)
            let edge = fluidOutline(center: center, rx: radius * 1.19, ry: radius,
                                    phase: phase + step * 0.28, stretch: 0.13)
            context.fill(edge, with: .linearGradient(Gradient(colors: [
                ivory.opacity(0.85), rose.opacity(0.68), lavender.opacity(0.50), blue.opacity(0.58)
            ]), startPoint: CGPoint(x: center.x - radius, y: center.y - radius * 0.47),
                endPoint: CGPoint(x: center.x + radius, y: center.y + radius * 0.56)))
        }
        let radius = base * (0.224 + 0.014 * sin(phase))
        let orb = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius,
                                         width: radius * 2, height: radius * 2))
        context.fill(orb, with: .conicGradient(Gradient(colors: [rose, lavender, blue.opacity(0.55), rose, ivory, rose]),
                                               center: center, angle: .radians(phase)))
    }

    private func fluidOutline(center: CGPoint, rx: Double, ry: Double, phase: Double, stretch: Double) -> Path {
        var points: [CGPoint] = []
        for index in 0..<100 {
            let angle = Double(index) * (Double.pi / 50)
            let wave = sin(angle * 3 + phase)
            let variation = cos(angle * 5 - phase)
            let scale = 1.0 + stretch * wave + 0.045 * variation
            let x = Double(center.x) + cos(angle) * rx * scale
            let y = Double(center.y) + sin(angle) * ry * scale
            points.append(CGPoint(x: x, y: y))
        }
        var path = openPath(points)
        path.closeSubpath()
        return path
    }

    private func openPath(_ points: [CGPoint]) -> Path {
        var path = Path()
        path.addLines(points)
        return path
    }
}
