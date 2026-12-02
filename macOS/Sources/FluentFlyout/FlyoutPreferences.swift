import SwiftUI

struct FlyoutPreferences: View {
    @ObservedObject var model: FlyoutModel
    @State private var tab: SettingsTab = .playback

    private enum SettingsTab: String, CaseIterable {
        case playback = "Playback"
        case lyrics = "Lyrics"
        case desktop = "Desktop"
        case wallpaper = "Wallpaper"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Settings section", selection: $tab) {
                ForEach(SettingsTab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            Divider()
            Group {
                switch tab {
                case .playback: playback
                case .lyrics: lyrics
                case .desktop: desktop
                case .wallpaper: wallpaper
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var lyrics: some View {
        VStack(alignment: .leading, spacing: 12) {
            choices("Lyrics Source", values: LyricsMode.allCases, selection: $model.lyricsMode) { $0.label }
            choices("Lyrics Side", values: LyricsSide.allCases, selection: $model.lyricsSide) { $0.rawValue }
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
            Toggle("Show Wallpaper Behind Player", isOn: $model.desktopShowsWallpaper)
            if model.desktopShowsWallpaper {
                choices("Player Wallpaper Style", values: WallpaperStyle.allCases, selection: $model.desktopWallpaperStyle) {
                    $0.rawValue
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
            choices("Vinyl Effect", values: ArtworkEffect.allCases, selection: $model.vinylEffect) { $0.rawValue }
            choices("Visualizer Colors", values: SpectrumPalette.allCases, selection: $model.spectrumPalette) {
                $0.rawValue
            }
            Divider()
            Toggle("Show track-change flyouts", isOn: $model.announceTracks)
            Toggle("Show track title in menu bar", isOn: $model.showMenuBarTitle)
        }
    }

    private var wallpaper: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Live Visualizer Wallpaper", isOn: $model.liveWallpaper)
            choices("Wallpaper Style", values: WallpaperStyle.allCases, selection: $model.wallpaperStyle) { $0.rawValue }
            choices("Wallpaper Layout", values: PlaybackLayout.allCases, selection: $model.wallpaperLayout) { $0.label }
            Toggle("Show Album Cover or Vinyl", isOn: $model.wallpaperShowsArtwork)
                .disabled(model.wallpaperLayout == .spectrum)
            Divider()
            Toggle("Match Song Colors", isOn: $model.wallpaperMatchesSong)
            Toggle("Move to the Beat", isOn: $model.wallpaperReactsToBeat)
            if !model.wallpaperMatchesSong {
                ColorPicker("Primary Color", selection: color($model.wallpaperPrimary, fallback: .purple),
                            supportsOpacity: false)
                ColorPicker("Secondary Color", selection: color($model.wallpaperSecondary, fallback: .pink),
                            supportsOpacity: false)
                Button("Restore Preset Colors") {
                    model.wallpaperPrimary = nil
                    model.wallpaperSecondary = nil
                }
                .disabled(model.wallpaperPrimary == nil && model.wallpaperSecondary == nil)
            }
            Text("Color and beat settings also apply to the Desktop Player background.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func color(_ stored: Binding<String?>, fallback: Color) -> Binding<Color> {
        Binding(get: { WallpaperColor.decode(stored.wrappedValue) ?? fallback }, set: {
            if let hex = WallpaperColor.encode($0) { stored.wrappedValue = hex }
        })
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
