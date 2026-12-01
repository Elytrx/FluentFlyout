import SwiftUI

struct FlyoutView: View {
    @ObservedObject var model: FlyoutModel
    var desktop = false
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var seekPosition: Double?
    @State private var artworkAccent: Color?

    private var accent: Color { artworkAccent ?? Color(red: 0.56, green: 0.84, blue: 0.81) }

    var body: some View {
        Group {
            if desktop {
                GeometryReader { geometry in
                    let artworkSize = min(210, max(58, min(geometry.size.width * 0.34, geometry.size.height * 0.31)))
                    ScrollView {
                        content(artworkSize: artworkSize)
                            .frame(minHeight: geometry.size.height, alignment: .center)
                    }
                }
            } else {
                content(artworkSize: 82)
                    .frame(width: 354)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background { backdrop }
        .environment(\.colorScheme, .dark)
        .tint(accent)
        .onAppear { updateAccent(from: model.artwork) }
        .onChange(of: model.artwork) { updateAccent(from: $0) }
        .onChange(of: model.track?.key) { _ in seekPosition = nil }
    }

    private func content(artworkSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: desktop ? 11 : 15) {
            HStack {
                Label("Now Playing", systemImage: "waveform")
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(1.2)
                    .textCase(.uppercase)
                    .foregroundStyle(accent)
                Spacer()
                options
            }

            if let track = model.track {
                trackDetails(track, artworkSize: artworkSize)
                playback(for: track)
            } else {
                emptyState
            }
            AudioVisualizerView(visualizer: model.visualizer, accent: accent)

            accessRows
            if let error = model.playbackError {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            if let output = model.output {
                volume(output)
            }
        }
        .padding(17)
    }

    private var backdrop: some View {
        ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(Color(red: 0.07, green: 0.08, blue: 0.10).opacity(reduceTransparency ? 1 : 0.80))
            RadialGradient(
                colors: [accent.opacity(0.20), accent.opacity(0.06), .clear],
                center: .topLeading, startRadius: 10, endRadius: 265
            )
            LinearGradient(
                colors: [.white.opacity(0.045), .clear], startPoint: .top, endPoint: .bottom
            )
        }
        .accessibilityHidden(true)
    }

    private func trackDetails(_ track: Track, artworkSize: CGFloat) -> some View {
        HStack(spacing: 14) {
            ArtworkTile(artwork: model.artwork, size: artworkSize, accent: accent)
                .shadow(color: .black.opacity(0.40), radius: 7, y: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title)
                    .font(.system(size: desktop ? min(44, max(19, artworkSize * 0.30)) : 25,
                                  weight: .medium, design: .serif))
                    .lineLimit(2)
                    .truncationMode(.tail)
                if !track.artist.isEmpty {
                    Text(track.artist)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(track.album.isEmpty ? track.key.player.name : "\(track.album) · \(track.key.player.name)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private var options: some View {
        Menu {
            if desktop {
                Button("Hide Desktop Player") { model.toggleDesktopPlayer?() }
                Button("Reset Player Size & Position") { model.resetDesktopPlayer?() }
            } else {
                Button("Desktop Player") { model.toggleDesktopPlayer?() }
            }
            Button("Spotify Library…") { model.showSpotifyLibrary?() }
            Button("Now Playing Display") { model.showNowPlayingDisplay?() }
            Divider()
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
            Image(systemName: "ellipsis")
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 30, height: 24)
                .background(.white.opacity(0.08), in: Capsule())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("FluentFlyout options")
        .accessibilityLabel("FluentFlyout options")
    }

    private func playback(for track: Track) -> some View {
        VStack(spacing: 10) {
            if track.duration > 0 {
                let progress = min(seekPosition ?? track.position, track.duration)
                VStack(spacing: 3) {
                    Slider(
                        value: Binding(get: { progress }, set: { seekPosition = $0 }),
                        in: 0...track.duration
                    ) { Text("Playback position") } onEditingChanged: { editing in
                        guard !editing, let seekPosition else { return }
                        model.perform(.seek(seekPosition))
                        self.seekPosition = nil
                    }
                    .labelsHidden()
                    .accessibilityLabel("Playback position")
                    .controlSize(.small)
                    .disabled(model.commandInProgress)
                    HStack {
                        Text(timestamp(progress))
                        Spacer()
                        Text(timestamp(track.duration))
                    }
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                }
            }
            HStack(spacing: 23) {
                transport("Previous track", symbol: "backward.end.fill", command: .previous)
                transport(
                    track.isPlaying ? "Pause" : "Play",
                    symbol: track.isPlaying ? "pause.fill" : "play.fill",
                    command: .playPause,
                    prominent: true
                )
                transport("Next track", symbol: "forward.end.fill", command: .next)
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
                .font(.system(size: prominent ? 17 : 13, weight: .semibold))
                .foregroundStyle(prominent ? accent : .primary)
                .frame(width: prominent ? 42 : 32, height: prominent ? 38 : 32)
                .background {
                    if prominent {
                        RoundedRectangle(cornerRadius: 13)
                            .fill(accent.opacity(0.13))
                            .overlay {
                                RoundedRectangle(cornerRadius: 13).strokeBorder(accent.opacity(0.46))
                            }
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private var emptyState: some View {
        HStack(spacing: 14) {
            ArtworkTile(artwork: nil, size: 58, accent: accent)
            VStack(alignment: .leading, spacing: 5) {
                Text("Nothing playing").font(.system(.title3, design: .serif).weight(.medium))
                Text(model.source.map { "Start playback in \($0.name)." } ?? "Start playback in Music or Spotify.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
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

    private func updateAccent(from artwork: NSImage?) {
        artworkAccent = artwork.flatMap(CoverAccent.color(for:))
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
                .labelsHidden()
                .accessibilityLabel("System output volume")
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
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 9))
        .overlay {
            RoundedRectangle(cornerRadius: 9).strokeBorder(.white.opacity(0.07))
                .allowsHitTesting(false)
        }
    }

    private func timestamp(_ seconds: Double) -> String {
        let total = Int(min(seconds, 359_999))
        let remaining = total % 60
        return "\(total / 60):\(remaining < 10 ? "0" : "")\(remaining)"
    }
}

private enum CoverAccent {
    static func color(for image: NSImage) -> Color? {
        guard let cover = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        var rgba = [UInt8](repeating: 0, count: 4)
        rgba.withUnsafeMutableBytes { pixel in
            let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            guard let context = CGContext(data: pixel.baseAddress, width: 1, height: 1,
                                          bitsPerComponent: 8, bytesPerRow: 4,
                                          space: colorSpace, bitmapInfo: bitmapInfo) else { return }
            context.interpolationQuality = .high
            context.draw(cover, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        let alpha = CGFloat(rgba[3])
        guard alpha > 0 else { return nil }
        let color = NSColor(srgbRed: CGFloat(rgba[0]) / alpha, green: CGFloat(rgba[1]) / alpha,
                            blue: CGFloat(rgba[2]) / alpha, alpha: 1)
        guard color.saturationComponent >= 0.10 else { return nil }
        return Color(
            hue: Double(color.hueComponent),
            saturation: Double(min(max(color.saturationComponent, 0.34), 0.54)),
            brightness: 0.96
        )
    }
}

struct ArtworkTile: View {
    let artwork: NSImage?
    let size: CGFloat
    let accent: Color

    var body: some View {
        ZStack {
            if let artwork {
                Image(nsImage: artwork).resizable().scaledToFill()
            } else {
                LinearGradient(colors: [accent.opacity(0.25), accent.opacity(0.05)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle()
                    .strokeBorder(accent.opacity(0.20))
                    .frame(width: size * 0.72, height: size * 0.72)
                Circle()
                    .strokeBorder(accent.opacity(0.32))
                    .frame(width: size * 0.55, height: size * 0.55)
                Image(systemName: "music.note")
                    .font(.system(size: size * 0.25, weight: .medium))
                    .foregroundStyle(accent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 11))
        .overlay {
            RoundedRectangle(cornerRadius: 11).strokeBorder(.white.opacity(0.14))
        }
        .accessibilityHidden(true)
    }
}

private struct TrackHeader: View {
    let track: Track
    let artwork: NSImage?
    let artworkSize: CGFloat

    var body: some View {
        HStack(spacing: 12) {
            ArtworkTile(artwork: artwork, size: artworkSize, accent: .secondary)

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
