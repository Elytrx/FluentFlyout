import Foundation

enum Player: String, CaseIterable, Identifiable, Sendable {
    case music, spotify

    var id: String { rawValue }

    var name: String {
        switch self {
        case .music: return "Music"
        case .spotify: return "Spotify"
        }
    }

    var bundleIdentifier: String {
        switch self {
        case .music: return "com.apple.Music"
        case .spotify: return "com.spotify.client"
        }
    }
}

struct Track: Equatable, Sendable {
    struct Key: Hashable, Sendable {
        let player: Player
        let identifier: String
    }

    let key: Key
    let title: String
    let artist: String
    let album: String
    let duration: TimeInterval
    var position: TimeInterval
    var isPlaying: Bool
}

enum PlayerStatus: Equatable, Sendable {
    case closed
    case needsPermission
    case denied
    case idle
    case unavailable
    case active(Track)

    var track: Track? {
        guard case let .active(track) = self else { return nil }
        return track
    }
}

enum PlaybackCommand: Sendable {
    case previous, playPause, next, seek(TimeInterval)
}

enum Cover: Sendable {
    case bytes(Data)
    case remote(URL)
}

protocol MediaProviding: Sendable {
    func status(of player: Player) async -> PlayerStatus
    func requestPermission(for player: Player) async
    func perform(_ command: PlaybackCommand, on track: Track.Key) async throws
    func cover(for track: Track.Key) async -> Cover?
    func lyrics(for track: Track.Key) async -> String?
}

enum PlaybackError: Error {
    case playerClosed, trackChanged
}

actor DemoMedia: MediaProviding {
    private let tracks = [
        ("A Walk at Dusk", "Harbor Static", "Quiet Signals", 232.0),
        ("Blue Hour", "Harbor Static", "Quiet Signals", 191.0),
        ("Night Ferry", "Coastline Radio", "The Long Way Home", 207.0)
    ]
    private var index = 0
    private var isPlaying = true
    private var position: TimeInterval = 54
    private var lastUpdate = Date()

    func status(of player: Player) -> PlayerStatus {
        guard player == .music else { return .closed }
        advance()
        let (title, artist, album, duration) = tracks[index]
        return .active(Track(
            key: .init(player: player, identifier: String(index)),
            title: title, artist: artist, album: album, duration: duration,
            position: position, isPlaying: isPlaying
        ))
    }

    func requestPermission(for player: Player) {}

    func perform(_ command: PlaybackCommand, on track: Track.Key) throws {
        advance()
        switch command {
        case .previous:
            index = (index + tracks.count - 1) % tracks.count
            position = 0
        case .playPause:
            isPlaying.toggle()
        case .next:
            index = (index + 1) % tracks.count
            position = 0
        case let .seek(seconds):
            position = min(max(seconds, 0), tracks[index].3)
        }
    }

    func cover(for track: Track.Key) -> Cover? { nil }

    func lyrics(for track: Track.Key) -> String? {
        let words: String
        switch track.identifier {
        case "0":
            words = """
                [00:00.00] The windows catch the evening light
                [00:12.00] A silver thread across the road
                [00:24.00] We take it slow through empty streets
                [00:38.00] And watch the painted shadows grow
                [00:52.00] I leave a little room for quiet
                [01:05.00] To hear the lanterns coming on
                [01:18.00] The city folds itself around us
                [01:32.00] And the long way feels like home
                """
        case "1":
            words = """
                [00:00.00] Blue light settles on the floor
                [00:12.00] A pulse beneath the closing door
                [00:24.00] We let the evening come undone
                [00:38.00] One little signal at a time
                """
        case "2":
            words = """
                [00:00.00] A lantern drifts across the pier
                [00:12.00] The water holds the moon awhile
                [00:24.00] A gentle hand lets go the rope
                [00:38.00] And every mile becomes a smile
                """
        default: return nil
        }
        return words
    }

    private func advance() {
        let now = Date()
        if isPlaying {
            position += max(0, now.timeIntervalSince(lastUpdate))
            if position >= tracks[index].3 {
                index = (index + 1) % tracks.count
                position = 0
            }
        }
        lastUpdate = now
    }
}
