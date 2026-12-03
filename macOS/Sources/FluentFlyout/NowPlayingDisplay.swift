import SwiftUI

struct NowPlayingDisplay: View {
    @ObservedObject var model: FlyoutModel
    @ObservedObject private var visualizer: AudioVisualizer
    @State private var showsSettings = false
    let close: () -> Void

    init(model: FlyoutModel, close: @escaping () -> Void) {
        self.model = model
        self.visualizer = model.visualizer
        self.close = close
    }

    var body: some View {
        GeometryReader { geometry in
            let coverSize = min(92, max(44, geometry.size.height * 0.11))
            VStack(spacing: 12) {
                toolbar
                HStack(spacing: 20) {
                    let lyricsWidth = min(660, max(215, geometry.size.width * 0.40))
                    if model.lyricsMode != .off, model.lyricsSide == .left {
                        lyricsPanel(width: lyricsWidth)
                    }
                    PlaybackStage(model: model, layout: model.displayLayout)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if model.lyricsMode != .off, model.lyricsSide == .right {
                        lyricsPanel(width: lyricsWidth)
                    }
                }
                if model.displayNeedsAudio && visualizer.state == .unavailable {
                    AudioAccessHint()
                }
                playbackBar(coverSize: coverSize)
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .sheet(isPresented: $showsSettings) {
                FlyoutSettingsPanel(model: model, close: { showsSettings = false })
                    .frame(width: min(760, max(470, geometry.size.width - 72)),
                           height: min(660, max(330, geometry.size.height - 80)))
                    .environment(\.colorScheme, .dark)
            }
        }
        .background {
            ConfiguredWallpaper(model: model, style: model.wallpaperStyle)
                .overlay {
                    LinearGradient(colors: [.black.opacity(0.42), .black.opacity(0.14), .black.opacity(0.36)],
                                   startPoint: .top, endPoint: .bottom)
                        .allowsHitTesting(false)
                }
        }
        .environment(\.colorScheme, .dark)
        .onChange(of: model.displayLayout) { _ in if model.displayNeedsAudio { visualizer.start() } }
        .onExitCommand {
            if showsSettings { showsSettings = false } else { close() }
        }
    }

    private func lyricsPanel(width: CGFloat) -> some View {
        NowPlayingLyrics(model: model)
            .id(model.track?.key)
            .id(model.lyricsMode)
            .frame(width: width)
    }

    private var toolbar: some View {
        HStack {
            Label("Now Playing", systemImage: "waveform")
                .font(.headline)
            Spacer()
            Picker("Layout", selection: $model.displayLayout) {
                ForEach(PlaybackLayout.allCases, id: \.self) { Text($0.label).tag($0) }
            }
            .fixedSize()
            if model.displayNeedsAudio {
                Button { visualizer.toggle() } label: {
                    Label(visualizer.actionLabel, systemImage: "waveform")
                        .labelStyle(.iconOnly)
                        .padding(7)
                }
                .buttonStyle(.borderless)
                .help(visualizer.actionLabel)
            }
            Button { showsSettings.toggle() } label: {
                Label("Settings", systemImage: "gearshape")
            }
            .buttonStyle(.bordered)
            .keyboardShortcut(",", modifiers: .command)
            Button(action: close) {
                Label("Close display", systemImage: "xmark")
                    .labelStyle(.iconOnly)
                    .padding(7)
            }
            .buttonStyle(.borderless)
        }
    }

    private func playbackBar(coverSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                if model.displayLayout == .spectrum {
                    ArtworkTile(artwork: model.artwork, size: coverSize, accent: model.spectrumColors[0])
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(model.track?.title ?? "Nothing playing")
                        .font(.title2.weight(.semibold))
                        .lineLimit(1)
                    Text(model.track.map {
                        [$0.artist, $0.album].filter { !$0.isEmpty }.joined(separator: " · ")
                    } ?? "Start playback in Music or Spotify.")
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let track = model.track {
                    Button { model.perform(.previous) } label: {
                        Label("Previous track", systemImage: "backward.end.fill")
                    }
                    Button { model.perform(.playPause) } label: {
                        Label(track.isPlaying ? "Pause" : "Play", systemImage: track.isPlaying ? "pause.fill" : "play.fill")
                    }
                    Button { model.perform(.next) } label: {
                        Label("Next track", systemImage: "forward.end.fill")
                    }
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.bordered)
            .controlSize(.large)
            PlayerAccessRows(model: model)
            if let error = model.playbackError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(18)
        .background(.black.opacity(0.56), in: RoundedRectangle(cornerRadius: 16))
    }
}
