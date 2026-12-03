import Foundation

enum LyricsLookup: Equatable, Sendable {
    case found(SongLyrics)
    case instrumental
    case missing
    case unavailable
}

actor LyricsCatalog {
    private let session: URLSession
    private var lyricCache: [Track.Key: LyricsLookup] = [:]
    private var pending: [Track.Key: Task<LyricsLookup, Never>] = [:]
    private var lyricsRetryAfter = Date.distantPast

    init(session: URLSession = URLSession(configuration: .ephemeral)) {
        self.session = session
    }

    func lyrics(for track: Track) async -> LyricsLookup {
        if let cached = lyricCache[track.key] { return cached }
        if let request = pending[track.key] { return await request.value }
        let request = Task { await fetchLyrics(for: track) }
        pending[track.key] = request
        defer { pending[track.key] = nil }
        return await request.value
    }

    private func fetchLyrics(for track: Track) async -> LyricsLookup {
        guard !track.title.isEmpty, !track.artist.isEmpty else { return .missing }
        guard Date.now >= lyricsRetryAfter else { return .unavailable }

        var query = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist)
        ]
        if !track.album.isEmpty {
            query.append(.init(name: "album_name", value: track.album))
        }
        if track.duration.isFinite, (1...3_600).contains(track.duration) {
            query.append(.init(name: "duration", value: String(Int(track.duration.rounded()))))
        }
        guard let url = Self.url(host: "lrclib.net", path: "/api/get", query: query) else { return .unavailable }
        var request = URLRequest(url: url, timeoutInterval: 10)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1"
        request.setValue("Flow/\(version) (https://github.com/Elytrx/FluentFlyout)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard !Task.isCancelled, let http = response as? HTTPURLResponse else { return .unavailable }
            let result: LyricsLookup
            switch http.statusCode {
            case 200:
                let record = try JSONDecoder().decode(LyricsResponse.self, from: data)
                if record.instrumental == true {
                    result = .instrumental
                } else if let lyrics = SongLyrics(synced: record.syncedLyrics, plain: record.plainLyrics) {
                    result = .found(lyrics)
                } else {
                    result = .missing
                }
            case 404:
                result = .missing
            case 429, 503:
                let delay = http.value(forHTTPHeaderField: "Retry-After").flatMap(Double.init) ?? 60
                lyricsRetryAfter = .now.addingTimeInterval(delay.isFinite ? max(1, delay) : 60)
                return .unavailable
            default:
                return .unavailable
            }
            if lyricCache.count >= 48 { lyricCache.removeAll(keepingCapacity: true) }
            lyricCache[track.key] = result
            return result
        } catch {
            return .unavailable
        }
    }

    private static func url(host: String, path: String, query: [URLQueryItem]) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path
        components.queryItems = query
        components.percentEncodedQuery = components.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return components.url
    }

    private struct LyricsResponse: Decodable {
        let syncedLyrics: String?
        let plainLyrics: String?
        let instrumental: Bool?
    }

}
