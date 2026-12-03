import SwiftUI

enum WallpaperDestination: String, CaseIterable {
    case display = "Wallpaper & Now Playing"
    case desktopPlayer = "Desktop Player"
}

struct WallpaperPreferences: View {
    @ObservedObject var model: FlyoutModel
    @Binding var destination: WallpaperDestination

    private var selection: Binding<WallpaperStyle> {
        destination == .display ? $model.wallpaperStyle : $model.desktopWallpaperStyle
    }

    private var allowsReaction: Bool {
        model.wallpaperStyle.isAnimated || (model.desktopShowsWallpaper && model.desktopWallpaperStyle.isAnimated)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Picker("Apply Wallpaper To", selection: $destination) {
                ForEach(WallpaperDestination.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            previewAndMotion
            WallpaperGallery(selection: selection)
            Divider()
            wallpaperControls
        }
    }

    private var previewAndMotion: some View {
        let style = selection.wrappedValue
        let speedLabel = model.wallpaperSpeed == 0 ? "Paused"
            : "\(model.wallpaperSpeed.formatted(.number.precision(.fractionLength(0...1))))×"
        return HStack(alignment: .center, spacing: 18) {
            Color.black
                .aspectRatio(16.0 / 9, contentMode: .fit)
                .overlay {
                    WallpaperBackdrop(style: style,
                                      albumColors: model.wallpaperMatchesSong ? model.wallpaperSongColors : [],
                                      primary: WallpaperColor.decode(model.wallpaperPrimary),
                                      secondary: WallpaperColor.decode(model.wallpaperSecondary),
                                      speed: model.wallpaperSpeed)
                        .id(style)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .frame(maxWidth: 278)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text(style.rawValue).font(.headline)
                HStack {
                    Text("Motion Speed")
                    Spacer(minLength: 8)
                    Text(speedLabel).monospacedDigit().foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
                Slider(value: $model.wallpaperSpeed, in: WallpaperMotionClock.speedRange, step: 0.1) {
                    Text("Motion Speed")
                }
                .labelsHidden()
                .accessibilityValue(speedLabel)
                if destination == .display {
                    Toggle("Show on Desktop", isOn: $model.liveWallpaper)
                } else {
                    Toggle("Show Behind Player", isOn: $model.desktopShowsWallpaper)
                }
            }
            .frame(minWidth: 165, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var wallpaperControls: some View {
        VStack(alignment: .leading, spacing: 12) {
            if destination == .display {
                Picker("Wallpaper Layout", selection: $model.wallpaperLayout) {
                    ForEach(PlaybackLayout.allCases, id: \.self) { Text($0.label).tag($0) }
                }
                Toggle("Show Artwork and Track Caption", isOn: $model.wallpaperShowsArtwork)
                Divider()
            }
            Toggle("React to Music", isOn: $model.wallpaperReactsToBeat)
                .disabled(!allowsReaction)
                .help("Music reaction is available for animated wallpapers.")
            if model.wallpaperReactsToBeat, allowsReaction {
                Picker("React To", selection: $model.wallpaperReaction) {
                    ForEach(WallpaperReaction.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                Slider(value: $model.wallpaperSensitivity, in: 0.2...2) { Text("Reaction Strength") }
            }
            Divider()
            Toggle("Match Song Colors", isOn: $model.wallpaperMatchesSong)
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
        }
    }

    private func color(_ stored: Binding<String?>, fallback: Color) -> Binding<Color> {
        Binding(get: { WallpaperColor.decode(stored.wrappedValue) ?? fallback }, set: {
            if let hex = WallpaperColor.encode($0) { stored.wrappedValue = hex }
        })
    }
}

private struct WallpaperGallery: View {
    @Binding var selection: WallpaperStyle
    private static let styles = WallpaperStyle.allCases.filter { $0.artwork != nil }
        + WallpaperStyle.allCases.filter { $0.artwork == nil }
    private let columns = [GridItem(.adaptive(minimum: 138, maximum: 225), spacing: 12, alignment: .top)]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Self.styles, id: \.self) { style in
                let selected = selection == style
                Button {
                    selection = style
                } label: {
                    VStack(alignment: .leading, spacing: 7) {
                        WallpaperThumbnail(style: style)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .overlay(alignment: .topTrailing) {
                                if selected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 16, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(4)
                                        .background(.black.opacity(0.60), in: Circle())
                                        .padding(5)
                                        .accessibilityHidden(true)
                                }
                            }
                        Text(style.rawValue)
                            .font(.callout.weight(selected ? .semibold : .medium))
                            .lineLimit(1)
                            .padding(.horizontal, 3)
                    }
                    .padding(6)
                    .padding(.bottom, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(selected ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.055),
                                in: RoundedRectangle(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(selected ? Color.accentColor : Color.primary.opacity(0.12),
                                          lineWidth: selected ? 1.5 : 1)
                    }
                    .contentShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(style.rawValue)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .accessibilityLabel("Wallpaper Styles")
    }
}

private struct WallpaperThumbnail: View {
    let style: WallpaperStyle

    var body: some View {
        Color.black
            .aspectRatio(16.0 / 9, contentMode: .fit)
            .overlay {
                if let image = style.artwork?.thumbnail {
                    Image(nsImage: image).resizable().scaledToFill()
                } else if style == .album {
                    AlbumBackdrop(colors: [], phase: 0.78)
                } else {
                    Canvas { context, size in
                        WallpaperBackdrop(style: style, albumColors: [])
                            .drawFrame(context, size: size, phase: 0.78, movement: 0)
                    }
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
