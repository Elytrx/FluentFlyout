import SwiftUI

struct AlbumBackdrop: View {
    let colors: [Color]
    var lastBeat: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(red: 0.019, green: 0.020, blue: 0.043)
            ribbons
                .id(colors)
                .transition(.opacity)
            RadialGradient(colors: [.black.opacity(0.32), .clear],
                           center: .center, startRadius: 65, endRadius: 490)
            LinearGradient(colors: [.black.opacity(0.30), .clear, .clear, .black.opacity(0.62)],
                           startPoint: .top, endPoint: .bottom)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9), value: colors)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private var ribbons: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24, paused: reduceMotion)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 48)
            let phase = reduceMotion ? 0.0 : time * Double.pi / 24 + WallpaperBeat.amount(since: lastBeat, at: timeline.date) * 0.42
            Canvas { context, size in
                drawRibbons(in: context, size: size, phase: phase)
            }
        }
    }

    private func drawRibbons(in context: GraphicsContext, size: CGSize, phase: Double) {
        let primary = colors.first ?? Color(red: 0.11, green: 0.66, blue: 0.97)
        let secondary = colors.dropFirst().first ?? Color(red: 0.32, green: 0.30, blue: 0.94)
        let highlight = colors.dropFirst(2).first ?? primary
        let center = CGPoint(x: size.width * (0.55 + 0.19 * sin(phase)),
                             y: size.height * (0.43 + 0.11 * cos(phase)))
        let glow = Gradient(colors: [secondary.opacity(0.23), primary.opacity(0.10), .clear])
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .radialGradient(
            glow, center: center, startRadius: 0, endRadius: max(size.width, size.height) * 0.72))

        let gradient = Gradient(colors: [secondary.opacity(0.10), primary.opacity(0.47),
                                         highlight.opacity(0.35), primary.opacity(0.08)])
        let shading = GraphicsContext.Shading.linearGradient(gradient,
            startPoint: CGPoint(x: 0, y: size.height * 0.82),
            endPoint: CGPoint(x: size.width, y: size.height * 0.14))
        for ribbon in 0..<2 {
            let drift = phase + Double(ribbon) * 2.1
            let baseline = ribbon == 0 ? 0.52 : 0.47
            let profile = (0...72).map { step -> (x: Double, y: Double, width: Double) in
                let x = Double(step) / 72
                let y = baseline + 0.30 * sin(x * 8.8 - drift) + 0.085 * sin(x * 17 + drift)
                return (x, y, 0.09 + 0.57 * cos(x * 11.6 + drift))
            }
            for strand in 0..<30 {
                let spread = Double(strand) / 29 - 0.5
                var strandContext = context
                strandContext.opacity = (1 - abs(spread)) * (ribbon == 0 ? 1 : 0.53)
                let points = profile.map { point in
                    CGPoint(x: point.x * size.width, y: (point.y + spread * point.width) * size.height)
                }
                var path = Path()
                path.addLines(points)
                strandContext.stroke(path, with: shading, lineWidth: 0.75)
            }
        }
    }
}
