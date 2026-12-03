import SwiftUI

extension WallpaperBackdrop {
    func atlas(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        let width = Double(size.width)
        let height = Double(size.height)
        let unit = min(width, height)
        let bounds = Path(CGRect(origin: .zero, size: size))
        let paper = tint(Color(red: 0.97, green: 0.94, blue: 0.84), secondary: true)
        let toast = tint(Color(red: 0.76, green: 0.64, blue: 0.45), secondary: true)
        let ink = tint(Color(red: 0.10, green: 0.31, blue: 0.31))
        context.fill(bounds, with: .linearGradient(Gradient(colors: [toast, paper, paper, toast]),
            startPoint: .zero, endPoint: CGPoint(x: width, y: height)))

        var grid = Path()
        let gridStep = unit * 0.075
        for x in stride(from: gridStep / 2, to: width, by: gridStep) {
            grid.move(to: CGPoint(x: x, y: 0))
            grid.addLine(to: CGPoint(x: x, y: height))
        }
        for y in stride(from: gridStep / 2, to: height, by: gridStep) {
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: width, y: y))
        }
        context.stroke(grid, with: .color(ink.opacity(0.14)), lineWidth: 0.5)

        let columns = min(84, max(34, Int(width / 13)))
        let rows = min(60, max(28, Int(height / 13)))
        let aspect = max(0.65, min(2.8, width / height))
        let west = 0.28 + 0.057 * sin(phase * 2)
        let east = 0.73 + 0.065 * cos(phase * 2)
        let north = 0.36 + 0.079 * cos(phase)
        let south = 0.71 + 0.082 * sin(phase)
        var vertices: [ContourVertex] = []
        vertices.reserveCapacity((columns + 1) * (rows + 1))
        for row in 0...rows {
            let y = Double(row) / Double(rows)
            for column in 0...columns {
                let x = Double(column) / Double(columns)
                let ridgeX = (x - west) * aspect
                let ridgeY = y - north
                let domeX = (x - east) * aspect
                let domeY = y - south
                let ridge = (1.67 + 0.24 * movement) * exp(-8 * ridgeX * ridgeX - 11 * ridgeY * ridgeY)
                let dome = 1.42 * exp(-10 * domeX * domeX - 6 * domeY * domeY)
                let relief = 0.29 * sin(17 * x + 2.5 * sin(7 * y + phase) + phase)
                let valley = 0.23 * cos(11 * y - 7 * x + sin(phase * 2))
                vertices.append(ContourVertex(point: CGPoint(x: x * width, y: y * height),
                                              height: ridge + dome + relief + valley))
            }
        }
        var contours = TerrainContours()
        for row in 0..<rows {
            for column in 0..<columns {
                let top = row * (columns + 1) + column
                let bottom = top + columns + 1
                contours.addCell(vertices[top], vertices[top + 1], vertices[bottom + 1], vertices[bottom])
            }
        }
        context.stroke(contours.minor, with: .color(ink.opacity(0.51)),
                       style: StrokeStyle(lineWidth: 0.72, lineCap: .round))
        context.stroke(contours.major, with: .color(ink.opacity(0.86)),
                       style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
    }

    func prism(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        let width = Double(size.width)
        let height = Double(size.height)
        let center = CGPoint(x: width / 2, y: height / 2)
        let radius = hypot(width, height) * 0.57
        let bounds = Path(CGRect(origin: .zero, size: size))
        let ink = tint(Color(red: 0.044, green: 0.026, blue: 0.105))
        let palette = [
            ink,
            tint(Color(red: 0.09, green: 0.19, blue: 0.37)),
            tint(Color(red: 0.10, green: 0.52, blue: 0.53)),
            tint(Color(red: 0.28, green: 0.89, blue: 0.72)),
            tint(Color(red: 0.29, green: 0.12, blue: 0.42), secondary: true),
            tint(Color(red: 0.70, green: 0.26, blue: 0.52), secondary: true),
            tint(Color(red: 0.98, green: 0.57, blue: 0.36), secondary: true),
            tint(Color(red: 0.99, green: 0.91, blue: 0.63), secondary: true)
        ]
        let rings = [0.0, 0.16, 0.31, 0.49, 0.71, 0.93, 1.20]
        let spokes = [0.0, 0.32, 0.70, 1.0]
        let sector = Double.pi / 6
        let rotation = phase / 6 + 0.16 * sin(2 * phase) + movement * 0.055
        var facets = Array(repeating: Path(), count: palette.count)
        var seams = Path()
        for reflection in 0..<12 {
            // Reflect every second sector across its edge, as in an optical kaleidoscope.
            let mirrored = !reflection.isMultiple(of: 2)
            let start = rotation + Double(reflection) * sector
            var vertices: [CGPoint] = []
            for (ring, scale) in rings.enumerated() {
                for (spoke, offset) in spokes.enumerated() {
                    let wave = sin(phase * 2 + Double(ring) * 1.2 + Double(spoke) * 1.7)
                    let distance = radius * scale * (1 + 0.085 * wave)
                    let sweep = (0.14 * wave + 0.06 * movement) * sin(offset * .pi)
                    let fraction = min(1, max(0, offset + sweep))
                    let theta = start + sector * (mirrored ? 1 - fraction : fraction)
                    vertices.append(CGPoint(x: center.x + cos(theta) * distance,
                                            y: center.y + sin(theta) * distance))
                }
            }
            for ring in 0..<(rings.count - 1) {
                for wedge in 0..<(spokes.count - 1) {
                    let inner = ring * spokes.count + wedge
                    let outer = inner + spokes.count
                    let a = vertices[inner]
                    let b = vertices[inner + 1]
                    let c = vertices[outer]
                    let d = vertices[outer + 1]
                    let tone = (3 * ring + 5 * wedge) % palette.count
                    facets[tone].addPath(polygon([a, c, d]))
                    facets[(tone + 3) % palette.count].addPath(polygon([a, d, b]))
                    seams.addLines([b, a, c, d, a])
                }
            }
        }
        context.fill(bounds, with: .color(ink))
        for (facet, color) in zip(facets, palette) {
            context.fill(facet, with: .linearGradient(Gradient(colors: [color, color.opacity(0.81), color]),
                startPoint: .zero, endPoint: CGPoint(x: width, y: height)))
        }
        context.stroke(seams, with: .color(palette[7].opacity(0.22)), lineWidth: 0.7)
        context.fill(bounds, with: .radialGradient(Gradient(colors: [.clear, ink.opacity(0.59)]),
            center: center, startRadius: radius * 0.24, endRadius: radius))
    }

    func tiles(_ context: GraphicsContext, size: CGSize, phase: Double, movement: Double) {
        let width = Double(size.width)
        let height = Double(size.height)
        let unit = min(width, height)
        let bounds = Path(CGRect(origin: .zero, size: size))
        let ink = tint(Color(red: 0.041, green: 0.072, blue: 0.086))
        let top = tint(Color(red: 0.32, green: 0.61, blue: 0.63))
        let left = tint(Color(red: 0.14, green: 0.35, blue: 0.39))
        let right = tint(Color(red: 0.08, green: 0.20, blue: 0.25))
        let litTop = tint(Color(red: 0.89, green: 0.67, blue: 0.40), secondary: true)
        let litLeft = tint(Color(red: 0.59, green: 0.36, blue: 0.26), secondary: true)
        let litRight = tint(Color(red: 0.32, green: 0.19, blue: 0.23), secondary: true)
        let gloss = tint(Color(red: 0.84, green: 0.94, blue: 0.91))
        context.fill(bounds, with: .color(ink))

        let pitchX = unit * (unit < 260 ? 0.094 : 0.067)
        let pitchY = pitchX * 0.52
        let tileX = pitchX * 0.91
        let tileY = pitchY * 0.91
        let radius = Int(ceil(width / (4 * pitchX) + height * 0.74 / (2 * pitchY))) + 2
        // Draw each row of equal depth from back to front so the nearest pillars cover distant faces.
        for diagonal in (-2 * radius)...(2 * radius) {
            let groundY = height * 0.49 + Double(diagonal) * pitchY
            guard groundY + tileY > 0, groundY < height + unit * 0.22 else { continue }
            let start = max(-radius, diagonal - radius)
            let end = min(radius, diagonal + radius)
            for column in start...end {
                let row = diagonal - column
                let across = column - row
                let x = width / 2 + Double(across) * pitchX
                guard x + tileX > 0, x - tileX < width else { continue }
                let wave = sin(Double(diagonal) * 0.48 + Double(across) * 0.18 - phase * 3)
                let crossWave = cos(Double(across) * 0.52 + phase * 2)
                let crest = 0.5 + 0.30 * wave + 0.20 * crossWave
                let elevation = unit * (0.014 + crest * crest * (0.136 + 0.025 * movement))
                let y = groundY - elevation
                let west = CGPoint(x: x - tileX, y: y)
                let east = CGPoint(x: x + tileX, y: y)
                let near = CGPoint(x: x, y: y + tileY)
                let foot = CGPoint(x: x, y: groundY + tileY)
                let leftBase = CGPoint(x: x - tileX, y: groundY)
                let rightBase = CGPoint(x: x + tileX, y: groundY)
                let far = CGPoint(x: x, y: y - tileY)
                let isBrass = (across + 2 * diagonal).isMultiple(of: 17)
                context.fill(polygon([west, near, foot, leftBase]), with: .color(isBrass ? litLeft : left))
                context.fill(polygon([near, east, rightBase, foot]), with: .color(isBrass ? litRight : right))
                context.fill(polygon([far, east, near, west]), with: .color(isBrass ? litTop : top))
                var highlight = Path()
                highlight.addLines([west, far, east])
                context.stroke(highlight, with: .color(gloss.opacity(0.18 + crest * 0.24)), lineWidth: 0.65)
            }
        }
        context.fill(bounds, with: .linearGradient(Gradient(colors: [ink.opacity(0.78), .clear, ink.opacity(0.31)]),
            startPoint: .zero, endPoint: CGPoint(x: width * 0.13, y: height)))
    }
}

private struct ContourVertex {
    let point: CGPoint
    let height: Double

    func crossing(to next: Self, at level: Double) -> CGPoint? {
        guard (height < level) != (next.height < level) else { return nil }
        let fraction = (level - height) / (next.height - height)
        return CGPoint(x: point.x + (next.point.x - point.x) * fraction,
                       y: point.y + (next.point.y - point.y) * fraction)
    }
}

private struct TerrainContours {
    private static let firstLevel = -0.40
    private static let spacing = 0.085
    private(set) var minor = Path()
    private(set) var major = Path()

    mutating func addCell(_ a: ContourVertex, _ b: ContourVertex, _ c: ContourVertex, _ d: ContourVertex) {
        let low = min(a.height, b.height, c.height, d.height)
        let high = max(a.height, b.height, c.height, d.height)
        let first = Int(ceil((low - Self.firstLevel) / Self.spacing))
        let last = Int(floor((high - Self.firstLevel) / Self.spacing))
        guard first <= last else { return }
        for index in first...last {
            let level = Self.firstLevel + Double(index) * Self.spacing
            let top = a.crossing(to: b, at: level)
            let right = b.crossing(to: c, at: level)
            let bottom = c.crossing(to: d, at: level)
            let left = d.crossing(to: a, at: level)
            if let top, let right, let bottom, let left {
                // A saddle crosses all four edges. Use the cell center to choose which corners to join.
                let center = (a.height + b.height + c.height + d.height) / 4
                if (center < level) == (a.height < level) {
                    add(top, right, index: index)
                    add(bottom, left, index: index)
                } else {
                    add(top, left, index: index)
                    add(right, bottom, index: index)
                }
            } else {
                let points = [top, right, bottom, left].compactMap { $0 }
                if points.count == 2 { add(points[0], points[1], index: index) }
            }
        }
    }

    private mutating func add(_ a: CGPoint, _ b: CGPoint, index: Int) {
        if index.isMultiple(of: 4) {
            major.move(to: a)
            major.addLine(to: b)
        } else {
            minor.move(to: a)
            minor.addLine(to: b)
        }
    }
}

private func polygon(_ points: [CGPoint]) -> Path {
    var path = Path()
    path.addLines(points)
    path.closeSubpath()
    return path
}
