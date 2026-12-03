import SwiftUI

enum LyricsSide: String, CaseIterable {
    case left = "Left"
    case right = "Right"

    var angle: Double { self == .right ? -18 : 18 }
}

struct NowPlayingLyrics: View {
    @ObservedObject var model: FlyoutModel
    var interactive = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var result: LyricsLookup?
    @State private var attempts = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Lyrics", systemImage: "quote.bubble")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
            }
            .padding(.horizontal, 10)

            Group {
                if model.track == nil {
                    message("Play a song to see its lyrics.")
                } else {
                    switch result {
                    case let .found(lyrics):
                        lyricSurface(lyrics)
                    case .instrumental:
                        message("This track is instrumental.")
                    case .missing:
                        message(model.lyricsMode == .musicLibrary
                                ? "No lyrics in Music. Choose Automatic in Settings to look them up."
                                : "No lyrics found for this track.")
                    case .unavailable:
                        VStack(spacing: 12) {
                            Text("Lyrics are temporarily unavailable.")
                            if interactive { Button("Try Again") { attempts += 1 } }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    case nil:
                        ProgressView("Finding lyrics…")
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .background {
                if model.lyricsShowsBox { RoundedRectangle(cornerRadius: 24).fill(.black.opacity(0.36)) }
            }
            .overlay {
                if model.lyricsShowsBox {
                    RoundedRectangle(cornerRadius: 24).strokeBorder(.white.opacity(0.12)).allowsHitTesting(false)
                }
            }
            .shadow(color: .black.opacity(model.lyricsShowsBox ? 0 : 0.92), radius: 3, y: 1)
            .shadow(color: .black.opacity(model.lyricsShowsBox ? 0 : 0.65), radius: 9, y: 3)
            .rotation3DEffect(.degrees(model.lyricsSide.angle), axis: (x: 0, y: 1, z: 0), perspective: 0.58)
            .padding(.horizontal, 12)
            .padding(.vertical, 15)
        }
        .task(id: attempts) { await loadLyrics() }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func lyricSurface(_ lyrics: SongLyrics) -> some View {
        GeometryReader { geometry in
            let size = min(54, max(22, geometry.size.width * 0.080))
            let margin = min(33, max(16, geometry.size.width * 0.075))
            let standard = PlaybackTypeface.font(model.playbackTypeface, size: size)
            let emphasized = PlaybackTypeface.font(model.playbackTypeface, size: size, bold: true)
            TimelineView(.animation(minimumInterval: 0.18, paused: !lyrics.isTimed || model.track?.isPlaying != true)) {
                timeline in
                let active = lyrics.activeLine(at: model.playbackPosition(at: timeline.date))
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: size * 0.47) {
                            ForEach(lyrics.lines) { line in
                                let isActive = line.id == active
                                Text(verbatim: line.text)
                                    .font(isActive ? emphasized : standard)
                                    .foregroundStyle(.white.opacity(!lyrics.isTimed || isActive ? 1 : 0.57))
                                    .lineSpacing(4)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .accessibilityAddTraits(isActive ? .isSelected : [])
                                    .id(line.id)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, lyrics.isTimed ? max(12, geometry.size.height * 0.34) : 12)
                    }
                    .scrollIndicators(lyrics.isTimed || !interactive ? .hidden : .visible)
                    .mask {
                        if lyrics.isTimed {
                            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .white, location: 0.14),
                                                   .init(color: .white, location: 0.86), .init(color: .clear, location: 1)],
                                           startPoint: .top, endPoint: .bottom)
                        } else {
                            Color.white
                        }
                    }
                    .onAppear {
                        if let active { proxy.scrollTo(active, anchor: .center) }
                    }
                    .onChange(of: active) { line in
                        guard let line else { return }
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.34)) {
                            proxy.scrollTo(line, anchor: .center)
                        }
                    }
                }
            }
            .padding(.horizontal, margin)
            .padding(.vertical, 18)
        }
        .clipped()
    }

    private func loadLyrics() async {
        guard let track = model.track else { return }
        let mode = model.lyricsMode
        result = nil
        let local = await model.localTrackLyrics(for: track.key)
        guard !Task.isCancelled else { return }
        if let local = SongLyrics(synced: nil, plain: local) {
            result = .found(local)
        } else if mode == .automatic {
            // Skip requests for tracks the listener passes over quickly.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled else { return }
            let online = await model.lyricsCatalog.lyrics(for: track)
            guard !Task.isCancelled else { return }
            result = online
        } else {
            result = .missing
        }

    }
}
