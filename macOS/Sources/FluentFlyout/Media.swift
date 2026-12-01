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
    struct Key: Equatable, Sendable {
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
