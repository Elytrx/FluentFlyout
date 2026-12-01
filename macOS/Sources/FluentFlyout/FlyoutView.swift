import SwiftUI

struct FlyoutView: View {
    @ObservedObject var model: FlyoutModel
    @State private var seekPosition: Double?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label("Now Playing", systemImage: "waveform")
                    .font(.headline)
                    .foregroundStyle(.primary)
                Spacer()
                options
            }

            if let track = model.track {
                TrackHeader(track: track, artwork: model.artwork, artworkSize: 62)
                playback(for: track)
            } else {
                emptyState
            }

            accessRows
            if let error = model.playbackError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            if let output = model.output {
                Divider()
                volume(output)
            }
        }
        .padding(18)
        .frame(width: 330)
        .fixedSize(horizontal: false, vertical: true)
        .onChange(of: model.track?.key) { _ in seekPosition = nil }
    }

    private var options: some View {
        Menu {
            Picker("Playback source", selection: $model.source) {
                Text("Automatic").tag(nil as Player?)
                ForEach(Player.allCases) { player in
                    Text(player.name).tag(Optional(player))
                }
            }
            Divider()
            Toggle("Show track-change flyouts", isOn: $model.announceTracks)
            Toggle("Show track title in menu bar", isOn: $model.showMenuBarTitle)
            Divider()
            Button("Quit FluentFlyout") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 16))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("FluentFlyout options")
    }

    private func playback(for track: Track) -> some View {
        VStack(spacing: 9) {
            if track.duration > 0 {
                let progress = min(seekPosition ?? track.position, track.duration)
                Slider(
                    value: Binding(get: { progress }, set: { seekPosition = $0 }),
                    in: 0...track.duration
                ) { Text("Playback position") } onEditingChanged: { editing in
                    guard !editing, let seekPosition else { return }
                    model.perform(.seek(seekPosition))
                    self.seekPosition = nil
                }
                .controlSize(.small)
                .disabled(model.commandInProgress)
                HStack {
                    Text(timestamp(progress))
                    Spacer()
                    Text(timestamp(track.duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
            HStack(spacing: 25) {
                transport("Previous track", symbol: "backward.fill", command: .previous)
                transport(
                    track.isPlaying ? "Pause" : "Play",
                    symbol: track.isPlaying ? "pause.fill" : "play.fill",
                    command: .playPause,
                    prominent: true
                )
                transport("Next track", symbol: "forward.fill", command: .next)
            }
            .frame(maxWidth: .infinity)
            .disabled(model.commandInProgress)
        }
    }

    private func transport(
        _ title: String, symbol: String, command: PlaybackCommand, prominent: Bool = false
    ) -> some View {
        Button {
            model.perform(command)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 18 : 14, weight: .semibold))
                .frame(width: prominent ? 42 : 32, height: prominent ? 42 : 32)
                .background {
                    if prominent { Circle().fill(.primary.opacity(0.08)) }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Nothing playing").font(.title3.weight(.semibold))
            Text(model.source.map { "Start playback in \($0.name)." } ?? "Start playback in Music or Spotify.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
    }

    private var accessRows: some View {
        ForEach(model.source.map { [$0] } ?? Player.allCases) { player in
            switch model.statuses[player] {
            case .needsPermission:
                HStack {
                    Text(player.name).font(.callout)
                    Spacer()
                    Button(model.connecting.contains(player) ? "Connecting…" : "Connect") {
                        model.connect(player)
                    }
                    .disabled(model.connecting.contains(player))
                    .accessibilityLabel("Connect \(player.name)")
                }
            case .denied:
                Text("Allow \(player.name) access in System Settings → Privacy & Security → Automation.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            case .unavailable:
                Text("Couldn’t read playback from \(player.name).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            default:
                EmptyView()
            }
        }
    }

    private func volume(_ output: OutputVolume) -> some View {
        HStack(spacing: 10) {
            let muted = output.muted == true
            Button {
                model.toggleMute()
            } label: {
                Image(systemName: muted || output.level == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .frame(width: 20)
            }
            .buttonStyle(.plain)
            .disabled(!output.canMute || output.muted == nil)
            .help(muted ? "Unmute output" : "Mute output")
            .accessibilityLabel(muted ? "Unmute system output" : "Mute system output")

            if let level = output.level, output.canAdjust {
                Slider(value: Binding(get: { level }, set: model.setVolume), in: 0...1) {
                    Text("System output volume")
                }
                .controlSize(.small)
                Text(level, format: .percent.precision(.fractionLength(0)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 38, alignment: .trailing)
            } else {
                Text("Volume is controlled by the output device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func timestamp(_ seconds: Double) -> String {
        let total = Int(min(seconds, 359_999))
        let remaining = total % 60
        return "\(total / 60):\(remaining < 10 ? "0" : "")\(remaining)"
    }
}

struct TrackHeader: View {
    let track: Track
    let artwork: NSImage?
    let artworkSize: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 9).fill(.primary.opacity(0.07))
                if let artwork {
                    Image(nsImage: artwork).resizable().scaledToFill()
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: artworkSize * 0.34))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: artworkSize, height: artworkSize)
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.headline)
                if !track.artist.isEmpty {
                    Text(track.artist).font(.callout).foregroundStyle(.secondary)
                }
                Text(track.album.isEmpty ? track.key.player.name : "\(track.album) · \(track.key.player.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

struct TrackChangeView: View {
    @ObservedObject var model: FlyoutModel
    let track: Track

    var body: some View {
        TrackHeader(track: track, artwork: model.track?.key == track.key ? model.artwork : nil, artworkSize: 46)
            .padding(14)
            .frame(width: 300)
    }
}
