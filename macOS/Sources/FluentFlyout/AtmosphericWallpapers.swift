import SwiftUI

extension WallpaperBackdrop {
    func starfield(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        let width = Double(size.width)
        let height = Double(size.height)
        let unit = min(width, height)
        let bounds = Path(CGRect(origin: .zero, size: size))
        let ink = tint(Color(red: 0.018, green: 0.024, blue: 0.072))
        let cobalt = tint(Color(red: 0.18, green: 0.42, blue: 0.96))
        let rose = tint(Color(red: 0.96, green: 0.48, blue: 0.77), secondary: true)
        let vanishing = CGPoint(x: width * (0.46 + 0.06 * sin(phase)),
                                y: height * (0.54 + 0.05 * cos(phase)))
        context.fill(bounds, with: .color(ink))
        context.fill(bounds, with: .radialGradient(Gradient(colors: [cobalt.opacity(0.38), .clear]),
            center: vanishing, startRadius: 0, endRadius: unit * 0.92))
        context.fill(bounds, with: .radialGradient(Gradient(colors: [rose.opacity(0.17), .clear]),
            center: CGPoint(x: width * 0.79, y: height * 0.13), startRadius: 0, endRadius: unit * 0.76))

        var distantStars = Path()
        let dustCount = unit < 260 ? 50 : 270
        for index in 0..<dustCount {
            let x = width * sample(index, 1)
            let y = height * sample(index, 2)
            let radius = 0.25 + 0.6 * sample(index, 3)
            distantStars.addEllipse(in: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
        }
        context.fill(distantStars, with: .color(cobalt.opacity(0.35)))

        let turns = phase / (2 * .pi)
        let diagonal = hypot(width, height)
        let starCount = unit < 260 ? 82 : 330
        var trails = Array(repeating: Path(), count: 6)
        var points = Array(repeating: Path(), count: 6)
        for index in 0..<starCount {
            let depth = wrapped(sample(index, 4) + turns * Double(3 + index % 4))
            let angle = sample(index, 5) * 2 * .pi
            let reach = diagonal * (0.34 + 0.52 * sample(index, 6))
            let rayX = cos(angle) * reach
            let rayY = sin(angle) * reach
            let distance = 0.06 + depth * depth
            let fade = min(1, depth * 10, (1 - depth) * 8)
            let length = (0.010 + depth * depth * 0.077) * (1 + movement * 0.32) * fade
            let head = CGPoint(x: vanishing.x + rayX * distance, y: vanishing.y + rayY * distance)
            let tail = CGPoint(x: head.x - rayX * length, y: head.y - rayY * length)
            let layer = min(2, Int(fade * (1 + 2 * depth))) + (index.isMultiple(of: 4) ? 3 : 0)
            trails[layer].move(to: tail)
            trails[layer].addLine(to: head)
            let radius = fade * (0.4 + depth * unit * 0.0015)
            points[layer].addEllipse(in: CGRect(x: head.x - radius, y: head.y - radius,
                                                 width: radius * 2, height: radius * 2))
        }
        for layer in trails.indices {
            let depth = Double(layer % 3)
            let ink = layer < 3 ? cobalt : rose
            context.stroke(trails[layer], with: .color(ink.opacity(0.19 + 0.25 * depth)),
                           style: StrokeStyle(lineWidth: 0.55 + depth * 0.34, lineCap: .round))
            context.fill(points[layer], with: .color(ink.opacity(0.50 + 0.20 * depth)))
        }
    }

    func rain(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        let width = Double(size.width)
        let height = Double(size.height)
        let unit = min(width, height)
        let bounds = Path(CGRect(origin: .zero, size: size))
        let slate = tint(Color(red: 0.035, green: 0.105, blue: 0.13))
        let jade = tint(Color(red: 0.25, green: 0.72, blue: 0.66))
        let amber = tint(Color(red: 1, green: 0.59, blue: 0.30), secondary: true)
        let glass = tint(Color(red: 0.76, green: 0.95, blue: 1))
        context.fill(bounds, with: .linearGradient(Gradient(colors: [slate, .black, slate]),
            startPoint: .zero, endPoint: CGPoint(x: width * 0.65, y: height)))
        context.fill(bounds, with: .radialGradient(Gradient(colors: [jade.opacity(0.29), .clear]),
            center: CGPoint(x: width * 0.28, y: height * 0.65), startRadius: 0, endRadius: unit * 0.92))
        // Keep the defocused lights far behind the fast streaks on the glass.
        for index in 0..<(unit < 260 ? 20 : 64) {
            let x = (sample(index, 7) + 0.015 * sin(phase + Double(index))) * width
            let y = (0.36 + 0.56 * sample(index, 8)) * height
            let radius = unit * (0.012 + 0.046 * sample(index, 9))
            let color = index.isMultiple(of: 3) ? jade : amber
            let opacity = 0.15 + 0.24 * sample(index, 10)
            let center = CGPoint(x: x, y: y)
            context.fill(oval(center: center, radiusX: radius, radiusY: radius), with: .radialGradient(
                Gradient(colors: [color.opacity(opacity), color.opacity(opacity * 0.50), .clear]),
                center: center, startRadius: radius * 0.08, endRadius: radius))
        }

        let turns = phase / (2 * .pi)
        var fine = Path()
        var near = Path()
        var drops = Path()
        var highlights = Path()
        for index in 0..<(unit < 260 ? 68 : 258) {
            let fall = wrapped(sample(index, 11) + turns * Double(6 + index % 6))
            let scale = sample(index, 12)
            let length = unit * (0.015 + 0.096 * scale * scale)
            let x = (sample(index, 13) + fall * 0.07) * width
            let y = (fall * 1.28 - 0.13) * height
            let slant = length * (0.32 + 0.16 * movement)
            let top = CGPoint(x: x - slant, y: y - length)
            let bottom = CGPoint(x: x, y: y)
            if scale < 0.76 {
                fine.move(to: top)
                fine.addLine(to: bottom)
            } else {
                near.move(to: top)
                near.addQuadCurve(to: bottom, control: CGPoint(x: x - slant * 0.3, y: y - length * 0.58))
                let radius = 0.6 + unit * 0.004 * (scale - 0.65) / 0.35
                drops.addPath(oval(center: bottom, radiusX: radius, radiusY: radius * 1.45))
                let glint = CGPoint(x: x - radius * 0.43, y: y + radius * 0.25)
                highlights.addPath(oval(center: glint, radiusX: radius * 0.30, radiusY: radius * 0.58))
            }
        }
        context.stroke(fine, with: .color(glass.opacity(0.16)), lineWidth: 0.6)
        context.stroke(near, with: .linearGradient(Gradient(colors: [glass.opacity(0.52), jade.opacity(0.20),
            glass.opacity(0.68)]), startPoint: .zero, endPoint: CGPoint(x: width, y: height)), lineWidth: 1.15)
        context.fill(drops, with: .color(slate.opacity(0.7)))
        context.stroke(drops, with: .color(glass.opacity(0.44)), lineWidth: 0.55)
        context.fill(highlights, with: .color(glass.opacity(0.70)))
    }

    func lanterns(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        let width = Double(size.width)
        let height = Double(size.height)
        let unit = min(width, height)
        let bounds = Path(CGRect(origin: .zero, size: size))
        let midnight = tint(Color(red: 0.034, green: 0.027, blue: 0.105), secondary: true)
        let twilight = tint(Color(red: 0.33, green: 0.13, blue: 0.32), secondary: true)
        let ember = tint(Color(red: 0.95, green: 0.24, blue: 0.09))
        let gold = tint(Color(red: 1, green: 0.72, blue: 0.32))
        let cream = tint(Color(red: 1, green: 0.93, blue: 0.72))
        context.fill(bounds, with: .linearGradient(Gradient(colors: [midnight, midnight, twilight, ember.opacity(0.82)]),
            startPoint: .zero, endPoint: CGPoint(x: width * 0.18, y: height * 1.15)))
        let dusk = CGPoint(x: width * (0.58 + 0.14 * sin(phase)), y: height * 1.09)
        context.fill(bounds, with: .radialGradient(Gradient(colors: [gold.opacity(0.34), .clear]),
            center: dusk, startRadius: 0, endRadius: unit * 0.92))

        let turns = phase / (2 * .pi)
        let distantCount = unit < 260 ? 14 : 27
        let foregroundCount = unit < 260 ? 5 : 8
        for index in 0..<(distantCount + foregroundCount) {
            let foreground = index >= distantCount
            let lane = Double(index - distantCount) / Double(foregroundCount)
            let progress = foreground ? wrapped(lane + turns * 2)
                : wrapped(sample(index, 14) + turns * Double(2 + index % 3))
            let y = height * (1.23 - 1.46 * progress)
            let turn = 2 * phase + 2 * .pi * sample(index, 15)
            let anchor = foreground ? 0.10 + 0.77 * lane + 0.11 * sample(index, 16) : sample(index, 16)
            let sway = unit * sin(turn) * (foreground ? 0.078 : 0.036)
            let x = width * (anchor + 0.07 * progress) + sway
            let depth = sample(index, 17)
            let radius = unit * (foreground ? 0.038 + 0.035 * depth : 0.007 + 0.018 * depth)
            let glow = 0.64 + 0.11 * sin(5 * phase + Double(index)) + 0.10 * movement
            var lantern = context
            lantern.opacity = min(1, progress * 12, (1 - progress) * 12)
            lantern.translateBy(x: x, y: y)
            lantern.rotate(by: .radians(0.26 * sin(turn) + 0.07 * movement))
            let radiusOfGlow = radius * (2.7 + 0.38 * movement)
            lantern.fill(oval(center: .zero, radiusX: radiusOfGlow, radiusY: radiusOfGlow),
                with: .radialGradient(Gradient(colors: [gold.opacity(glow * 0.55), ember.opacity(glow * 0.23), .clear]),
                    center: .zero, startRadius: 0, endRadius: radiusOfGlow))
            drawLantern(lantern, radius: radius, edge: ember, paper: gold, light: cream)
        }
    }
}

private func drawLantern(_ context: GraphicsContext, radius: Double, edge: Color, paper: Color, light: Color) {
    let top = -radius * 1.24
    let bottom = radius * 0.93
    let rim = radius * 0.68
    var body = Path()
    body.move(to: CGPoint(x: -rim, y: bottom))
    body.addQuadCurve(to: CGPoint(x: -radius, y: top + radius * 0.28),
                      control: CGPoint(x: -radius * 1.18, y: -radius * 0.23))
    body.addQuadCurve(to: CGPoint(x: radius, y: top + radius * 0.28),
                      control: CGPoint(x: 0, y: top - radius * 0.31))
    body.addQuadCurve(to: CGPoint(x: rim, y: bottom),
                      control: CGPoint(x: radius * 1.18, y: -radius * 0.23))
    body.closeSubpath()
    context.fill(body, with: .linearGradient(Gradient(colors: [edge, paper, light, paper, edge]),
        startPoint: CGPoint(x: -radius, y: top), endPoint: CGPoint(x: radius, y: bottom)))
    var seams = Path()
    for fraction in [-0.56, 0.28, 0.68] {
        seams.move(to: CGPoint(x: radius * fraction, y: top + radius * 0.24))
        seams.addQuadCurve(to: CGPoint(x: rim * fraction, y: bottom),
                           control: CGPoint(x: radius * fraction * 1.30, y: 0))
    }
    context.stroke(seams, with: .color(edge.opacity(0.28)), lineWidth: max(0.35, radius * 0.038))
    let base = oval(center: CGPoint(x: 0, y: bottom), radiusX: rim, radiusY: radius * 0.20)
    context.fill(base, with: .color(edge))
    context.stroke(base, with: .color(light), lineWidth: max(0.45, radius * 0.044))
    context.fill(oval(center: CGPoint(x: radius * 0.10, y: bottom),
                      radiusX: radius * 0.26, radiusY: radius * 0.08), with: .color(light))
}

private func oval(center: CGPoint, radiusX: Double, radiusY: Double) -> Path {
    Path(ellipseIn: CGRect(x: center.x - radiusX, y: center.y - radiusY,
                           width: radiusX * 2, height: radiusY * 2))
}

private func wrapped(_ value: Double) -> Double {
    value - floor(value)
}

private func sample(_ index: Int, _ channel: UInt32) -> Double {
    // Stable positions keep particles from changing identity between frames or across displays.
    var bits = UInt32(index) &* 0x9E37_79B9 &+ channel &* 0x85EB_CA6B
    bits ^= bits >> 16
    bits = bits &* 0x7FEB_352D
    bits ^= bits >> 15
    return Double(bits) / Double(UInt32.max)
}
