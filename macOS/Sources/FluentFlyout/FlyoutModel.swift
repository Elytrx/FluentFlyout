import AppKit
import SwiftUI

@MainActor
final class FlyoutModel: ObservableObject {
    let visualizer: AudioVisualizer
    @Published private(set) var statuses: [Player: PlayerStatus] = [:]
    @Published private(set) var track: Track?
    @Published private(set) var artwork: NSImage? {
        didSet { albumPalette = artwork.map(CoverAccent.palette(for:)) ?? [] }
    }
    private var albumPalette: [Color] = []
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

    var spectrumColors: [Color] {
        if spectrumPalette == .album, !albumPalette.isEmpty { return albumPalette }
        guard spectrumPalette != .rainbow, let track else {
            return [.orange, .yellow, .pink, .purple, .blue, .red]
        }
        // Use a stable seed so the same track keeps its palette across launches.
        let identity = "\(track.key.player.rawValue):\(track.key.identifier):\(track.title)"
        let seed = identity.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        let base = Double(seed) / Double(UInt32.max)
        return [-0.18, -0.08, 0, 0.13, 0.27, 0.40].map { offset in
            let hue = base + offset
            return Color(hue: hue - floor(hue), saturation: 0.76, brightness: 0.99)
        }
    }

    var showTrackChange: (() -> Void)?
    var updateMenuBar: (() -> Void)?
    var toggleDesktopPlayer: (() -> Void)?
    var resetDesktopPlayer: (() -> Void)?
    var showSpotifyLibrary: (() -> Void)?
    var showNowPlayingDisplay: (() -> Void)?
    var updateWallpaper: (() -> Void)?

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
                                     "trackSpectrumColors": true])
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
        if next != track { track = next }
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
