import SwiftUI

struct FlyoutSettingsPanel: View {
    @ObservedObject var model: FlyoutModel
    var windowActions = false
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label("Settings", systemImage: "gearshape")
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Done", action: close)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(22)
            Divider()
            FlyoutPreferences(model: model)
            if windowActions {
                Divider()
                HStack {
                    Button("Open Now Playing") {
                        close()
                        model.showNowPlayingDisplay?()
                    }
                    Button("Spotify Library…") {
                        close()
                        model.showSpotifyLibrary?()
                    }
                    Spacer()
                    Button("Quit Flow") { NSApp.terminate(nil) }
                }
                .padding(16)
            }
        }
        .onExitCommand(perform: close)
    }
}

struct FlyoutPreferences: View {
    @ObservedObject var model: FlyoutModel
    @State private var tab: SettingsTab = .playback
    @State private var wallpaperDestination: WallpaperDestination = .display

    private enum SettingsTab: String, CaseIterable {
        case playback = "Playback"
        case lyrics = "Lyrics"
        case desktop = "Desktop"
        case wallpaper = "Wallpaper"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Picker("Settings section", selection: $tab) {
                ForEach(SettingsTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .padding(.horizontal, 22)
            .padding(.vertical, 12)
            Divider()
            ScrollView {
                Group {
                    switch tab {
                    case .playback: playback
                    case .lyrics: lyrics
                    case .desktop: desktop
                    case .wallpaper: WallpaperPreferences(model: model, destination: $wallpaperDestination)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            .id(tab)
        }
    }

    private var lyrics: some View {
        VStack(alignment: .leading, spacing: 12) {
            choices("Lyrics Source", values: LyricsMode.allCases, selection: $model.lyricsMode) { $0.label }
            choices("Lyrics Side", values: LyricsSide.allCases, selection: $model.lyricsSide) { $0.rawValue }
            Toggle("Show Lyrics Box", isOn: $model.lyricsShowsBox)
            Toggle("Show Lyrics on Wallpaper", isOn: $model.wallpaperShowsLyrics)
                .disabled(model.lyricsMode == .off)
            Text("Automatic can send song details to LRCLIB to find lyrics.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            PlaybackFontPicker(selection: $model.playbackTypeface)
        }
    }

    private var desktop: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Show Desktop Player", isOn: $model.desktopPlayerVisible)
            choices("Desktop Player Layout", values: DesktopLayout.allCases, selection: $model.desktopLayout) {
                $0.rawValue
            }
            Slider(value: Binding(get: { model.desktopPlayerWidth }, set: { model.resizeDesktopPlayer?($0) }),
                   in: DesktopPlayer.minimumSize.width...DesktopPlayer.maximumSize.width) {
                Text("Desktop Player Size")
            }
            HStack {
                Text("Drag the player to move it.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset Size & Position") { model.resetDesktopPlayer?() }
            }
            Divider()
            Toggle("Show Playback Controls", isOn: $model.desktopShowsPlayback)
            Toggle("Show Volume Slider", isOn: $model.desktopShowsVolume)
            Divider()
            Toggle("Show Wallpaper Behind Player", isOn: $model.desktopShowsWallpaper)
            if model.desktopShowsWallpaper {
                Button("Choose Wallpaper…") {
                    wallpaperDestination = .desktopPlayer
                    tab = .wallpaper
                }
            }
            Divider()
            Slider(value: $model.desktopShadowStrength, in: 0...1) { Text("Text Shadow Strength") }
            Slider(value: $model.desktopShadowBlur, in: 0...18) { Text("Text Shadow Softness") }
            PlaybackFontPicker(selection: $model.playbackTypeface)
        }
    }

    private var playback: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Open Now Playing on Launch", isOn: $model.openNowPlayingOnLaunch)
            choices("Playback Source", values: [nil] + Player.allCases.map(Optional.some),
                    selection: $model.source) { $0?.name ?? "Automatic" }
            Divider()
            choices("Album Cover Effect", values: ArtworkEffect.allCases, selection: $model.albumEffect) { $0.rawValue }
            Slider(value: $model.albumRoundness, in: 0...1, step: 0.01) { Text("Album Cover Roundness") }
            choices("Vinyl Effect", values: ArtworkEffect.allCases, selection: $model.vinylEffect) { $0.rawValue }
            choices("Visualizer Colors", values: SpectrumPalette.allCases, selection: $model.spectrumPalette) {
                $0.rawValue
            }
            Slider(value: $model.visualizerThickness, in: 0.18...0.96) { Text("Artwork Bar Thickness") }
            Slider(value: $model.visualizerRoundness, in: 0...1) { Text("Artwork Bar Curviness") }
            Divider()
            Toggle("Show track-change flyouts", isOn: $model.announceTracks)
            Toggle("Show track title in menu bar", isOn: $model.showMenuBarTitle)
        }
    }

    private func choices<Value: Hashable>(_ title: String, values: [Value], selection: Binding<Value>,
                                          label: @escaping (Value) -> String) -> some View {
        DisclosureGroup {
            Picker(title, selection: selection) {
                ForEach(values, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            LabeledContent(title, value: label(selection.wrappedValue))
        }
    }
}

struct PlayerAccessRows: View {
    @ObservedObject var model: FlyoutModel

    var body: some View {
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
}
