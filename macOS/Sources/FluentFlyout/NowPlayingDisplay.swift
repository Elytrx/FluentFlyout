import SwiftUI

struct NowPlayingDisplay: View {
    @ObservedObject var model: FlyoutModel
    let close: () -> Void

    var body: some View {
        GeometryReader { geometry in
            let coverSize = min(720, max(90, min(geometry.size.width * 0.64, geometry.size.height - 260)))
            VStack(spacing: 12) {
                HStack {
                    Label("Now Playing", systemImage: "waveform")
                        .font(.headline)
                    Spacer()
                    Button(action: close) {
                        Label("Close display", systemImage: "xmark")
                            .labelStyle(.iconOnly)
                            .padding(7)
                    }
                    .buttonStyle(.borderless)
                    .keyboardShortcut(.cancelAction)
                }
                .foregroundStyle(.secondary)
                Spacer(minLength: 0)
                ArtworkTile(artwork: model.artwork, size: coverSize, accent: .mint)
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    AudioVisualizerView(visualizer: model.visualizer, accent: .mint, height: 42)
                    playbackBar
                }
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color(red: 0.035, green: 0.042, blue: 0.055))
        .environment(\.colorScheme, .dark)
        .onExitCommand(perform: close)
    }

    private var playbackBar: some View {
        HStack(spacing: 16) {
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
