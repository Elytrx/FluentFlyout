import SwiftUI

struct AudioCircleView: View {
    @ObservedObject var visualizer: AudioVisualizer
    let colors: [Color]
    var compact = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 25,
                                paused: reduceMotion || visualizer.state != .listening)) { timeline in
            let time = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 48)
            let phase = reduceMotion ? 0 : time * Double.pi / 24
            Canvas { context, size in
                draw(in: context, size: size, phase: phase)
            }
        }
        .accessibilityLabel("Audio Circle visualizer")
    }

    private func draw(in context: GraphicsContext, size: CGSize, phase: Double) {
        let side = min(size.width, size.height)
        guard side > 0 else { return }
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let count = compact ? 80 : 128
        let profile = AudioCircleProfile.radii(levels: visualizer.levels, count: count, phase: phase,
                                              motion: reduceMotion ? 0.38 : 1)
        let hues = colors.isEmpty ? [Color.yellow, .orange] : colors
        let gradient = Gradient(colors: hues + hues.prefix(1))
        let ink = GraphicsContext.Shading.conicGradient(gradient, center: center, angle: .radians(phase))
        let outer = contour(profile, center: center, side: side)
        let stroke = max(1.4, side * 0.007)
        var halo = context
        halo.opacity = 0.58
        halo.stroke(outer, with: ink, lineWidth: stroke * 2.7)

        // Nested, slightly offset dotted contours create a mesh inside the bright rim.
        let strands = compact ? 7 : 13
        for index in 1...strands {
            let fraction = Double(index) / Double(strands + 1)
            let inset = side * fraction * 0.24
            let wave = sin(phase + fraction * 3) * side * fraction * 0.045
            let origin = CGPoint(x: center.x + wave, y: center.y - wave * 0.55)
            let inner = contour(profile, center: origin, side: side - inset * 2)
            var filament = context
            filament.opacity = (1 - fraction) * 0.40
            filament.stroke(inner, with: ink, style: StrokeStyle(lineWidth: max(0.5, stroke * 0.29),
                lineCap: .round, dash: [0.7, max(2, side * 0.010)], dashPhase: fraction * side * 0.04))
        }
        context.stroke(outer, with: ink, style: StrokeStyle(lineWidth: stroke, lineJoin: .round))
    }

    private func contour(_ radii: [Double], center: CGPoint, side: CGFloat) -> Path {
        let step = 2 * Double.pi / Double(radii.count)
        let points = radii.enumerated().map { index, radius -> CGPoint in
            let angle = Double(index) * step - Double.pi / 2
            let distance = CGFloat(radius) * side
            let x = center.x + CGFloat(cos(angle)) * distance
            let y = center.y + CGFloat(sin(angle)) * distance
            return CGPoint(x: x, y: y)
        }
        func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        }
        var path = Path()
        path.move(to: midpoint(points[points.count - 1], points[0]))
        for index in points.indices {
            let next = points[(index + 1) % points.count]
            path.addQuadCurve(to: midpoint(points[index], next), control: points[index])
        }
        path.closeSubpath()
        return path
    }
}

enum AudioCircleProfile {
    static func radii(levels: [Float], count: Int, phase: Double, motion: Double) -> [Double] {
        let bass = levels.prefix(18)
        let pulse = Double(bass.reduce(0, +)) / Double(max(1, bass.count))
        return (0..<count).map { index in
            let angle = Double(index) * 2 * .pi / Double(count)
            // Cosine folds the band order back onto itself, so there is no seam in the ring.
            let position = (1 - cos(angle + phase)) * 0.5 * Double(max(0, levels.count - 1))
            let band = Int(position)
            let energy: Double
            if levels.isEmpty {
                energy = 0
            } else {
                let fraction = position - Double(band)
                let next = min(band + 1, levels.count - 1)
                energy = Double(levels[band]) * (1 - fraction) + Double(levels[next]) * fraction
            }
            let wave = 0.70 + 0.30 * sin(3 * angle + phase)
            return 0.385 + motion * (0.023 * pulse + 0.074 * energy * wave)
        }
    }
}
