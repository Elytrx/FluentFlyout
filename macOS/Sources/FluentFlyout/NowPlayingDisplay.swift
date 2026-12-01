import SwiftUI

struct NowPlayingDisplay: View {
    @ObservedObject var model: FlyoutModel
    @ObservedObject private var visualizer: AudioVisualizer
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
                HStack {
                    Label("Now Playing", systemImage: "waveform")
                        .font(.headline)
                    Spacer()
                    Picker("Layout", selection: $model.displayLayout) {
                        ForEach(PlaybackLayout.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .fixedSize()
                    if model.displayLayout.usesAudio {
                        Button { visualizer.toggle() } label: {
                            Label(visualizer.actionLabel, systemImage: "waveform")
                                .labelStyle(.iconOnly)
                                .padding(7)
                        }
                        .buttonStyle(.borderless)
                        .help(visualizer.actionLabel)
                    }
                    Button(action: close) {
                        Label("Close display", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                            .padding(7)
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
                }
                .foregroundStyle(.secondary)
                PlaybackStage(model: model, layout: model.displayLayout)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if model.displayLayout.usesAudio && visualizer.state == .unavailable {
                    AudioAccessHint()
                }
                playbackBar(coverSize: coverSize)
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.black)
        .environment(\.colorScheme, .dark)
        .onExitCommand(perform: close)
    }

    private func playbackBar(coverSize: CGFloat) -> some View {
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
        .padding(18)
        .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 16))
    }
}
