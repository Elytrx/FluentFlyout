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

    var usesAudio: Bool { self != .vinyl }
}

struct PlaybackStage: View {
    @ObservedObject var model: FlyoutModel
    let layout: PlaybackLayout

    var body: some View {
        GeometryReader { geometry in
            let available = min(geometry.size.width, geometry.size.height)
            let artworkSize = min(480, available * 0.63)
            let edgeDepth = min(86, available * 0.14)
            let colors = model.spectrumColors

            ZStack {
                switch layout {
                case .spectrum:
                    SpectrumView(visualizer: model.visualizer, colors: colors)
                        .padding(.horizontal, geometry.size.width * 0.035)
                        .padding(.vertical, geometry.size.height * 0.08)
                case .artwork:
                    ForEach(0..<4) { side in
                        SpectrumView(visualizer: model.visualizer, colors: colors, edge: side)
                            .frame(width: artworkSize, height: edgeDepth)
                            .offset(y: -(artworkSize + edgeDepth) / 2 - 6)
                            .rotationEffect(.degrees(Double(side) * 90))
                    }
                    ArtworkTile(artwork: model.artwork, size: artworkSize, accent: colors[0])
                        .accessibilityLabel("Album cover")
                case .vinyl:
                    VinylRecord(artwork: model.artwork, accent: colors[0], playing: model.track?.isPlaying == true)
                        .frame(width: min(560, available * 0.92), height: min(560, available * 0.92))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private struct VinylRecord: View {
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
                        let radius = center * (0.44 + Double(groove) * 0.0175)
                        let rect = CGRect(x: center - radius, y: center - radius,
                                          width: radius * 2, height: radius * 2)
                        context.stroke(Path(ellipseIn: rect),
                                       with: .color(.white.opacity(groove.isMultiple(of: 5) ? 0.14 : 0.055)))
                    }
                }
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: spinStart == nil)) { timeline in
                    ZStack {
                        ArtworkTile(artwork: artwork, size: diameter * 0.43, accent: accent)
                            .clipShape(Circle())
                        Circle()
                            .fill(accent)
                            .frame(width: diameter * 0.014, height: diameter * 0.014)
                            .offset(y: diameter * 0.177)
                    }
                    .rotationEffect(.degrees(angle(at: timeline.date)))
                }
                Circle().fill(.black).frame(width: diameter * 0.023, height: diameter * 0.023)
            }
            .overlay { Circle().strokeBorder(.white.opacity(0.14)) }
        }
        .onAppear { updateSpin() }
        .onChange(of: playing) { _ in updateSpin() }
        .onChange(of: reduceMotion) { _ in updateSpin() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vinyl record")
    }

    private func angle(at date: Date) -> Double {
        guard let spinStart else { return stoppedAngle }
        return (stoppedAngle + max(0, date.timeIntervalSince(spinStart)) * 200).truncatingRemainder(dividingBy: 360)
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
