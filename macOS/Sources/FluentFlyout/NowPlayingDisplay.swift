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
                if model.usesAudio(model.displayLayout) && visualizer.state == .unavailable {
                    AudioAccessHint()
                }
                playbackBar(coverSize: coverSize)
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .topTrailing) {
                if showsSettings {
                    settings(height: min(510, max(200, geometry.size.height - 116)))
                        .padding(.top, 68)
                        .padding(.trailing, 26)
                }
            }
        }
        .background { AlbumBackdrop(colors: model.albumPalette) }
        .environment(\.colorScheme, .dark)
        .onChange(of: model.displayLayout) { if model.usesAudio($0) { visualizer.start() } }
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
            if model.usesAudio(model.displayLayout) {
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

    private func settings(height: CGFloat) -> some View {
        VStack(spacing: 12) {
            HStack {
                Text("Settings")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done") { showsSettings = false }
            }
            ScrollView {
                FlyoutPreferences(model: model)
                    .padding(.vertical, 2)
            }
        }
        .padding(18)
        .frame(width: 370, height: height)
        .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 17))
        .overlay { RoundedRectangle(cornerRadius: 17).strokeBorder(.white.opacity(0.18)).allowsHitTesting(false) }
        .shadow(color: .black.opacity(0.6), radius: 20, y: 8)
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
