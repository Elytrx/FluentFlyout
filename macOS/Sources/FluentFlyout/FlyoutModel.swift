import AppKit
import SwiftUI

@MainActor
final class FlyoutModel: ObservableObject {
    let visualizer: AudioVisualizer
    @Published private(set) var statuses: [Player: PlayerStatus] = [:]
    @Published private(set) var track: Track?
    private var trackPositionUpdatedAt = Date.now
    @Published private(set) var artwork: NSImage? {
        didSet { albumPalette = artwork.map(CoverAccent.palette(for:)) ?? [] }
    }
    private(set) var albumPalette: [Color] = []
    @Published private(set) var output: OutputVolume?
    @Published private(set) var connecting: Set<Player> = []
    @Published private(set) var commandInProgress = false
    @Published private(set) var playbackError: String?
    @Published var source: Player? {
        didSet {
            defaults.set(source?.rawValue, forKey: "source")
            chooseTrack(announce: false)
        }
    }
    @Published var announceTracks: Bool {
        didSet { defaults.set(announceTracks, forKey: "announceTracks") }
    }
    @Published var showMenuBarTitle: Bool {
        didSet {
            defaults.set(showMenuBarTitle, forKey: "showMenuBarTitle")
            updateMenuBar?()
        }
    }
    @Published var liveWallpaper: Bool {
        didSet {
            defaults.set(liveWallpaper, forKey: "liveWallpaper")
            updateWallpaper?()
        }
    }
    @Published var spectrumPalette: SpectrumPalette {
        didSet { defaults.set(spectrumPalette.rawValue, forKey: "spectrumPalette") }
    }
    @Published var wallpaperLayout: PlaybackLayout {
        didSet {
            defaults.set(wallpaperLayout.rawValue, forKey: "wallpaperLayout")
            updateWallpaper?()
        }
    }
    @Published var displayLayout: PlaybackLayout {
        didSet { defaults.set(displayLayout.rawValue, forKey: "displayLayout") }
    }
    @Published var openNowPlayingOnLaunch: Bool {
        didSet { defaults.set(openNowPlayingOnLaunch, forKey: "openNowPlayingOnLaunch") }
    }
    @Published var lyricsMode: LyricsMode {
        didSet { defaults.set(lyricsMode.rawValue, forKey: "lyricsMode") }
    }
    @Published var lyricsSide: LyricsSide {
        didSet { defaults.set(lyricsSide.rawValue, forKey: "lyricsSide") }
    }
    @Published var lyricsShowsBox: Bool {
        didSet { defaults.set(lyricsShowsBox, forKey: "lyricsShowsBox") }
    }
    @Published var wallpaperShowsLyrics: Bool {
        didSet { defaults.set(wallpaperShowsLyrics, forKey: "wallpaperShowsLyrics") }
    }
    @Published var visualizerThickness: Double {
        didSet { defaults.set(visualizerThickness, forKey: "visualizerThickness") }
    }
    @Published var visualizerRoundness: Double {
        didSet { defaults.set(visualizerRoundness, forKey: "visualizerRoundness") }
    }
    @Published var albumRoundness: Double {
        didSet { defaults.set(albumRoundness, forKey: "albumRoundness") }
    }
    @Published var albumEffect: ArtworkEffect {
        didSet {
            defaults.set(albumEffect.rawValue, forKey: "albumEffect")
            updateArtworkEffects?()
        }
    }
    @Published var vinylEffect: ArtworkEffect {
        didSet {
            defaults.set(vinylEffect.rawValue, forKey: "vinylEffect")
            updateArtworkEffects?()
        }
    }
    @Published var wallpaperStyle: WallpaperStyle {
        didSet {
            defaults.set(wallpaperStyle.rawValue, forKey: "wallpaperStyle")
            if wallpaperRespondsToMusic(wallpaperStyle) { updateArtworkEffects?() }
        }
    }
    @Published var wallpaperMatchesSong: Bool {
        didSet { defaults.set(wallpaperMatchesSong, forKey: "wallpaperMatchesSong") }
    }
    @Published var wallpaperReactsToBeat: Bool {
        didSet {
            defaults.set(wallpaperReactsToBeat, forKey: "wallpaperReactsToBeat")
            updateArtworkEffects?()
        }
    }
    @Published var wallpaperReaction: WallpaperReaction {
        didSet { defaults.set(wallpaperReaction.rawValue, forKey: "wallpaperReaction") }
    }
    @Published var wallpaperSensitivity: Double {
        didSet { defaults.set(wallpaperSensitivity, forKey: "wallpaperSensitivity") }
    }
    @Published var wallpaperSpeed: Double {
        didSet {
            defaults.set(wallpaperSpeed, forKey: "wallpaperSpeed")
            if oldValue == 0, wallpaperSpeed > 0 { updateArtworkEffects?() }
        }
    }
    @Published var wallpaperShowsArtwork: Bool {
        didSet {
            defaults.set(wallpaperShowsArtwork, forKey: "wallpaperShowsArtwork")
            updateArtworkEffects?()
        }
    }
    @Published var wallpaperPrimary: String? {
        didSet { defaults.set(wallpaperPrimary, forKey: "wallpaperPrimary") }
    }
    @Published var wallpaperSecondary: String? {
        didSet { defaults.set(wallpaperSecondary, forKey: "wallpaperSecondary") }
    }
    @Published var desktopShowsWallpaper: Bool {
        didSet {
            defaults.set(desktopShowsWallpaper, forKey: "desktopShowsWallpaper")
            updateArtworkEffects?()
        }
    }
    @Published var desktopShowsPlayback: Bool {
        didSet { defaults.set(desktopShowsPlayback, forKey: "desktopShowsPlayback") }
    }
    @Published var desktopShowsVolume: Bool {
        didSet { defaults.set(desktopShowsVolume, forKey: "desktopShowsVolume") }
    }
    @Published var desktopWallpaperStyle: WallpaperStyle {
        didSet {
            defaults.set(desktopWallpaperStyle.rawValue, forKey: "desktopWallpaperStyle")
            if desktopShowsWallpaper, wallpaperRespondsToMusic(desktopWallpaperStyle) { updateArtworkEffects?() }
        }
    }
    @Published var desktopShadowStrength: Double {
        didSet { defaults.set(desktopShadowStrength, forKey: "desktopShadowStrength") }
    }
    @Published var desktopShadowBlur: Double {
        didSet { defaults.set(desktopShadowBlur, forKey: "desktopShadowBlur") }
    }
    @Published var playbackTypeface: String {
        didSet { defaults.set(playbackTypeface, forKey: "playbackTypeface") }
    }
    @Published var desktopPlayerVisible: Bool {
        didSet {
            defaults.set(desktopPlayerVisible, forKey: "desktopPlayerVisible")
            updateDesktopPlayer?()
        }
    }
    @Published var desktopLayout: DesktopLayout {
        didSet {
            defaults.set(desktopLayout.rawValue, forKey: "desktopLayout")
            updateDesktopPlayer?()
        }
    }
    @Published private(set) var desktopPlayerWidth: CGFloat
    let lyricsCatalog = LyricsCatalog()

    func usesAudio(_ layout: PlaybackLayout) -> Bool {
        switch layout {
        case .spectrum, .circle: return true
        case .artwork: return albumEffect == .spectrum
        case .vinyl: return vinylEffect == .spectrum
        }
    }

    func wallpaperRespondsToMusic(_ style: WallpaperStyle) -> Bool {
        wallpaperReactsToBeat && wallpaperSpeed > 0 && style.isAnimated
    }

    var displayNeedsAudio: Bool { wallpaperRespondsToMusic(wallpaperStyle) || usesAudio(displayLayout) }

    var wallpaperShowsStage: Bool { wallpaperShowsArtwork || wallpaperLayout == .spectrum || wallpaperLayout == .circle }

    var wallpaperNeedsAudio: Bool {
        wallpaperRespondsToMusic(wallpaperStyle) || (wallpaperShowsStage && usesAudio(wallpaperLayout))
    }

    var desktopNeedsAudio: Bool {
        usesAudio(desktopLayout.playbackLayout) || (desktopShowsWallpaper && wallpaperRespondsToMusic(desktopWallpaperStyle))
    }

    var wallpaperSongColors: [Color] {
        if !albumPalette.isEmpty { return albumPalette }
        return trackColors
    }

    var spectrumColors: [Color] {
        if spectrumPalette == .album, !albumPalette.isEmpty { return albumPalette }
        let rainbow: [Color] = [.orange, .yellow, .pink, .purple, .blue, .red]
        let colors = trackColors
        return spectrumPalette == .rainbow || colors.isEmpty ? rainbow : colors
    }

    private var trackColors: [Color] {
        guard let track else { return [] }
        // Use a stable seed so the same track keeps its palette across launches.
        let identity = "\(track.key.player.rawValue):\(track.key.identifier):\(track.title)"
        let seed = identity.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        let base = Double(seed) / Double(UInt32.max)
        return [-0.18, -0.08, 0, 0.13, 0.27, 0.40].map { offset in
            let hue = base + offset
            return Color(hue: hue - floor(hue), saturation: 0.76, brightness: 0.99)
        }
    }

    func playbackProgress(at date: Date) -> Double {
        guard let track, track.duration.isFinite, track.duration > 0 else { return 0 }
        return min(1, playbackPosition(at: date) / track.duration)
    }

    func playbackPosition(at date: Date) -> TimeInterval {
        guard let track, track.position.isFinite else { return 0 }
        let elapsed = track.isPlaying ? min(3, max(0, date.timeIntervalSince(trackPositionUpdatedAt))) : 0
        return max(0, track.position + elapsed)
    }

    func localTrackLyrics(for track: Track.Key) async -> String? { await media.lyrics(for: track) }

    func recordDesktopPlayerWidth(_ width: CGFloat) {
        if width != desktopPlayerWidth { desktopPlayerWidth = width }
    }

    var showTrackChange: (() -> Void)?
    var updateMenuBar: (() -> Void)?
    var updateDesktopPlayer: (() -> Void)?
    var resetDesktopPlayer: (() -> Void)?
    var resizeDesktopPlayer: ((CGFloat) -> Void)?
    var showSpotifyLibrary: (() -> Void)?
    var showNowPlayingDisplay: (() -> Void)?
    var showSettings: (() -> Void)?
    var updateWallpaper: (() -> Void)?
    var updateArtworkEffects: (() -> Void)?

    private let media: any MediaProviding
    private let defaults: UserDefaults
    private let demo: Bool
    private var polling = false
    private var coverTask: Task<Void, Never>?

    init(demo: Bool) {
        self.demo = demo
        visualizer = AudioVisualizer(demo: demo)
        media = demo ? DemoMedia() : AppleEventMedia()
        defaults = demo ? UserDefaults(suiteName: "io.github.elytrx.fluentflyout.demo")! : .standard
        defaults.register(defaults: ["announceTracks": true, "showMenuBarTitle": false,
                                     "trackSpectrumColors": true, "openNowPlayingOnLaunch": true,
                                     "wallpaperMatchesSong": true, "wallpaperShowsArtwork": true,
                                     "lyricsShowsBox": true, "desktopShowsPlayback": true,
                                     "desktopShowsVolume": true, "wallpaperSensitivity": 1.0, "wallpaperSpeed": 1.0,
                                     "visualizerThickness": 0.68, "visualizerRoundness": 0.0,
                                     "albumRoundness": 0.08,
                                     "desktopShadowStrength": 0.88, "desktopShadowBlur": 5.0])
        source = defaults.string(forKey: "source").flatMap(Player.init(rawValue:))
        announceTracks = defaults.bool(forKey: "announceTracks")
        showMenuBarTitle = defaults.bool(forKey: "showMenuBarTitle")
        liveWallpaper = defaults.bool(forKey: "liveWallpaper")
        spectrumPalette = defaults.string(forKey: "spectrumPalette").flatMap(SpectrumPalette.init(rawValue:))
            ?? (defaults.bool(forKey: "trackSpectrumColors") ? .track : .rainbow)
        wallpaperLayout = defaults.string(forKey: "wallpaperLayout").flatMap(PlaybackLayout.init(rawValue:))
            ?? .spectrum
        displayLayout = defaults.string(forKey: "displayLayout").flatMap(PlaybackLayout.init(rawValue:))
            ?? .spectrum
        openNowPlayingOnLaunch = defaults.bool(forKey: "openNowPlayingOnLaunch")
        lyricsMode = defaults.string(forKey: "lyricsMode").flatMap(LyricsMode.init(rawValue:)) ?? (demo ? .automatic : .off)
        lyricsSide = defaults.string(forKey: "lyricsSide").flatMap(LyricsSide.init(rawValue:)) ?? .right
        lyricsShowsBox = defaults.bool(forKey: "lyricsShowsBox")
        wallpaperShowsLyrics = defaults.bool(forKey: "wallpaperShowsLyrics")
        visualizerThickness = min(0.96, max(0.18, defaults.double(forKey: "visualizerThickness")))
        visualizerRoundness = min(1, max(0, defaults.double(forKey: "visualizerRoundness")))
        albumRoundness = min(1, max(0, defaults.double(forKey: "albumRoundness")))
        albumEffect = defaults.string(forKey: "albumEffect").flatMap(ArtworkEffect.init(rawValue:)) ?? .spectrum
        vinylEffect = defaults.string(forKey: "vinylEffect").flatMap(ArtworkEffect.init(rawValue:)) ?? .progress
        let savedWallpaperStyle = defaults.string(forKey: "wallpaperStyle").flatMap(WallpaperStyle.init(rawValue:)) ?? .album
        wallpaperStyle = savedWallpaperStyle
        wallpaperMatchesSong = defaults.bool(forKey: "wallpaperMatchesSong")
        wallpaperReactsToBeat = defaults.bool(forKey: "wallpaperReactsToBeat")
        wallpaperReaction = defaults.string(forKey: "wallpaperReaction").flatMap(WallpaperReaction.init(rawValue:)) ?? .beat
        wallpaperSensitivity = min(2, max(0.2, defaults.double(forKey: "wallpaperSensitivity")))
        wallpaperSpeed = WallpaperMotionClock.clampedSpeed(defaults.double(forKey: "wallpaperSpeed"))
        wallpaperShowsArtwork = defaults.bool(forKey: "wallpaperShowsArtwork")
        wallpaperPrimary = defaults.string(forKey: "wallpaperPrimary")
        wallpaperSecondary = defaults.string(forKey: "wallpaperSecondary")
        desktopShowsWallpaper = defaults.bool(forKey: "desktopShowsWallpaper")
        desktopShowsPlayback = defaults.bool(forKey: "desktopShowsPlayback")
        desktopShowsVolume = defaults.bool(forKey: "desktopShowsVolume")
        desktopWallpaperStyle = defaults.string(forKey: "desktopWallpaperStyle")
            .flatMap(WallpaperStyle.init(rawValue:)) ?? savedWallpaperStyle
        desktopShadowStrength = min(1, max(0, defaults.double(forKey: "desktopShadowStrength")))
        desktopShadowBlur = min(18, max(0, defaults.double(forKey: "desktopShadowBlur")))
        playbackTypeface = defaults.string(forKey: "playbackTypeface") ?? PlaybackTypeface.system
        desktopPlayerVisible = defaults.bool(forKey: "desktopPlayerVisible")
        desktopLayout = defaults.string(forKey: "desktopLayout").flatMap(DesktopLayout.init(rawValue:)) ?? .album
        let frame = defaults.string(forKey: "desktopPlayerFrame").map(NSRectFromString) ?? .zero
        desktopPlayerWidth = frame.width > 0
            ? min(DesktopPlayer.maximumSize.width, max(DesktopPlayer.minimumSize.width, frame.width))
            : DesktopPlayer.defaultSize.width
    }

    func refresh() async {
        if !demo {
            let volume = OutputVolume.read()
            if volume != output { output = volume }
        }
        guard !polling else { return }
        polling = true
        defer { polling = false }

        let media = media
        let connecting = connecting
        let newStatuses = await withTaskGroup(of: (Player, PlayerStatus).self) { group in
            for player in Player.allCases where !connecting.contains(player) {
                group.addTask { (player, await media.status(of: player)) }
            }
            var results: [Player: PlayerStatus] = [:]
            for await (player, status) in group {
                results[player] = status
            }
            return results
        }
        let updated = statuses.merging(newStatuses) { _, result in result }
        if updated != statuses { statuses = updated }
        chooseTrack(announce: true)
    }

    func connect(_ player: Player) {
        guard connecting.insert(player).inserted else { return }
        Task {
            await media.requestPermission(for: player)
            connecting.remove(player)
            await refresh()
        }
    }

    func perform(_ command: PlaybackCommand) {
        guard let track, !commandInProgress else { return }
        commandInProgress = true
        playbackError = nil
        Task {
            defer { commandInProgress = false }
            do {
                try await media.perform(command, on: track.key)
            } catch {
                playbackError = "Playback control failed. Try again."
            }
            await refresh()
        }
    }

    func setVolume(_ level: Double) {
        output?.setLevel(level)
        output = OutputVolume.read()
    }

    func toggleMute() {
        guard let output, let muted = output.muted else { return }
        output.setMuted(!muted)
        self.output = OutputVolume.read()
    }

    private func chooseTrack(announce: Bool) {
        let previous = track
        let next: Track?
        if let source {
            next = statuses[source]?.track
        } else {
            let currentPlayer = previous.flatMap { statuses[$0.key.player]?.track }
            let candidates = Player.allCases.compactMap { statuses[$0]?.track }
            next = currentPlayer?.isPlaying == true ? currentPlayer :
                candidates.first(where: \.isPlaying) ?? currentPlayer ?? candidates.first
        }
        if next != track {
            trackPositionUpdatedAt = .now
            track = next
        }
        guard previous?.key != next?.key else { return }
        playbackError = nil
        loadArtwork(for: next?.key)
        updateMenuBar?()
        if announce, announceTracks, let next, next.isPlaying, previous?.key.player == next.key.player {
            showTrackChange?()
        }
    }

    private func loadArtwork(for key: Track.Key?) {
        coverTask?.cancel()
        artwork = nil
        guard let key else { return }
        coverTask = Task {
            guard let cover = await media.cover(for: key), !Task.isCancelled else { return }
            let data: Data?
            switch cover {
            case let .bytes(bytes):
                data = bytes
            case let .remote(url):
                let request = URLRequest(url: url, timeoutInterval: 8)
                if let (bytes, response) = try? await URLSession.shared.data(for: request),
                   let response = response as? HTTPURLResponse, response.statusCode == 200,
                   response.mimeType?.hasPrefix("image/") == true {
                    data = bytes
                } else {
                    data = nil
                }
            }
            guard !Task.isCancelled, track?.key == key else { return }
            artwork = data.flatMap(NSImage.init(data:))
        }
    }
}
