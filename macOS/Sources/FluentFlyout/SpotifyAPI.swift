import CryptoKit
import Foundation
import Security

struct SpotifyPlaylist: Decodable, Equatable, Sendable {
    let id: String
    let name: String
    var uri: String { "spotify:playlist:\(id)" }
    var url: URL { URL(string: "https://open.spotify.com/playlist")!.appendingPathComponent(id) }
}

struct SpotifySong: Equatable, Sendable {
    let uri: String
    let name: String
    let artist: String

    var url: URL {
        URL(string: "https://open.spotify.com/track")!.appendingPathComponent(String(uri.dropFirst("spotify:track:".count)))
    }
}

enum SpotifySection: Equatable, Sendable {
    case playlists
    case playlist(SpotifyPlaylist)
    case saved
    case search(String)
}

struct SpotifyPage: Sendable {
    var playlists: [SpotifyPlaylist] = []
    var songs: [SpotifySong] = []
    var nextOffset: Int?
}

enum SpotifyLibraryError: LocalizedError {
    case invalidClientID, invalidCallback, notAuthorized, keychain(OSStatus), http(Int)
    case spotifyMissing, automationDenied, playerUnavailable

    var errorDescription: String? {
        switch self {
        case .invalidClientID: return "Enter the Client ID from your Spotify developer app."
        case .invalidCallback: return "Spotify sign-in could not be verified. Try connecting again."
        case .notAuthorized: return "Connect your Spotify account again to continue."
        case .keychain: return "FluentFlyout couldn’t access its Spotify credentials in Keychain."
        case .http(403): return "Spotify denied access. Check that your account can use this developer app."
        case .http(429): return "Spotify is limiting requests. Wait a moment and try again."
        case .http: return "Spotify couldn’t complete the request. Try again."
        case .spotifyMissing: return "Install the Spotify desktop app to play tracks from this widget."
        case .automationDenied: return "Allow Spotify access in System Settings → Privacy & Security → Automation."
        case .playerUnavailable: return "Spotify couldn’t start playback. Check that you’re signed into the desktop app."
        }
    }
}

enum SpotifyAPI {
    static let callbackScheme = "io.github.elytrx.fluentflyout"
    static let redirectURI = "\(callbackScheme)://spotify/callback"
    private static let base = URL(string: "https://api.spotify.com/v1")!
    private static let tokenURL = URL(string: "https://accounts.spotify.com/api/token")!

    struct AuthorizationRequest {
        let state = randomString()
        let verifier = randomString()
        let clientID: String

        var url: URL {
            let challenge = base64URL(SHA256.hash(data: Data(verifier.utf8)))
            var parts = URLComponents(string: "https://accounts.spotify.com/authorize")!
            parts.queryItems = [
                .init(name: "client_id", value: clientID),
                .init(name: "response_type", value: "code"),
                .init(name: "redirect_uri", value: redirectURI),
                .init(name: "scope", value: "playlist-read-private playlist-read-collaborative user-library-read user-read-private"),
                .init(name: "state", value: state),
                .init(name: "code_challenge_method", value: "S256"),
                .init(name: "code_challenge", value: challenge)
            ]
            return parts.url!
        }

        func code(from url: URL) throws -> String {
            let callback = URLComponents(url: url, resolvingAgainstBaseURL: false)
            guard callback?.scheme == callbackScheme, callback?.host == "spotify",
                  callback?.path == "/callback", let items = callback?.queryItems,
                  items.filter({ $0.name == "state" }).map(\.value) == [state] else {
                throw SpotifyLibraryError.invalidCallback
            }
            guard let code = items.first(where: { $0.name == "code" })?.value, !code.isEmpty else {
                throw SpotifyLibraryError.notAuthorized
            }
            return code
        }
    }

    struct Token: Decodable, Sendable {
        let accessToken: String
        let refreshToken: String?
        let expiresIn: TimeInterval

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token", refreshToken = "refresh_token", expiresIn = "expires_in"
        }
    }

    static func exchange(_ auth: AuthorizationRequest, code: String) async throws -> Token {
        try await token(parameters: [
            .init(name: "grant_type", value: "authorization_code"), .init(name: "code", value: code),
            .init(name: "client_id", value: auth.clientID), .init(name: "redirect_uri", value: redirectURI),
            .init(name: "code_verifier", value: auth.verifier)
        ])
    }

    static func refresh(_ credentials: SpotifyCredentials) async throws -> Token {
        try await token(parameters: [
            .init(name: "grant_type", value: "refresh_token"),
            .init(name: "client_id", value: credentials.clientID),
            .init(name: "refresh_token", value: credentials.refreshToken)
        ])
    }

    static func page(_ section: SpotifySection, offset: Int, accessToken: String) async throws -> SpotifyPage {
        let pageSize = 30
        switch section {
        case .playlists:
            let page: Response<SpotifyPlaylist> = try await get(
                "me/playlists", offset: offset, limit: pageSize, accessToken: accessToken
            )
            let playlists = page.items.compactMap { $0 }.filter { isID($0.id) }
            return SpotifyPage(playlists: playlists, nextOffset: page.nextOffset(after: offset))
        case let .playlist(playlist):
            let page: Response<PlaylistItem> = try await get(
                "playlists/\(playlist.id)/items", offset: offset, limit: pageSize, accessToken: accessToken
            )
            return SpotifyPage(songs: page.items.compactMap { $0?.item?.song }, nextOffset: page.nextOffset(after: offset))
        case .saved:
            let page: Response<SavedItem> = try await get(
                "me/tracks", offset: offset, limit: pageSize, accessToken: accessToken
            )
            return SpotifyPage(songs: page.items.compactMap { $0?.track?.song }, nextOffset: page.nextOffset(after: offset))
        case let .search(query):
            let result: SearchResponse = try await get(
                "search", offset: offset, limit: 10, accessToken: accessToken,
                extra: [.init(name: "type", value: "track"), .init(name: "q", value: query)]
            )
            guard let tracks = result.tracks else { return SpotifyPage() }
            return SpotifyPage(songs: tracks.items.compactMap { $0?.song }, nextOffset: tracks.nextOffset(after: offset))
        }
    }

    static func isID(_ value: String) -> Bool {
        value.count == 22 && value.utf8.allSatisfy { (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) }
    }

    private static func randomString() -> String {
        base64URL((0..<48).map { _ in UInt8.random(in: .min ... .max) })
    }

    private static func base64URL(_ bytes: some Sequence<UInt8>) -> String {
        Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func token(parameters: [URLQueryItem]) async throws -> Token {
        var form = URLComponents()
        form.queryItems = parameters
        var request = URLRequest(url: tokenURL, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B").data(using: .utf8)
        return try await decode(request, tokenRequest: true)
    }

    private static func get<T: Decodable>(
        _ path: String, offset: Int, limit: Int, accessToken: String, extra: [URLQueryItem] = []
    ) async throws -> T {
        var parts = URLComponents(url: base.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        parts.queryItems = [.init(name: "offset", value: String(offset)), .init(name: "limit", value: String(limit))] + extra
        // Encode literal plus characters in search text.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        var request = URLRequest(url: parts.url!, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        return try await decode(request)
    }

    private static func decode<T: Decodable>(_ request: URLRequest, tokenRequest: Bool = false) async throws -> T {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode else { throw URLError(.badServerResponse) }
        if status == 401 || (tokenRequest && status == 400) { throw SpotifyLibraryError.notAuthorized }
        guard status == 200 else { throw SpotifyLibraryError.http(status) }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private struct Response<Item: Decodable>: Decodable {
        let items: [Item?]
        let next: String?

        func nextOffset(after offset: Int) -> Int? {
            next == nil || items.isEmpty ? nil : offset + items.count
        }
    }

    private struct SearchResponse: Decodable { let tracks: Response<TrackItem>? }
    private struct SavedItem: Decodable { let track: TrackItem? }

    private struct PlaylistItem: Decodable {
        let item: TrackItem?
        enum CodingKeys: String, CodingKey { case item, track }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            item = try container.decodeIfPresent(TrackItem.self, forKey: .item)
                ?? container.decodeIfPresent(TrackItem.self, forKey: .track)
        }
    }

    private struct TrackItem: Decodable {
        struct Artist: Decodable { let name: String }
        let type: String?
        let uri: String?
        let name: String?
        let artists: [Artist]?

        var song: SpotifySong? {
            let prefix = "spotify:track:"
            guard type == nil || type == "track", let name, let uri, uri.hasPrefix(prefix),
                  SpotifyAPI.isID(String(uri.dropFirst(prefix.count))) else { return nil }
            return SpotifySong(uri: uri, name: name, artist: artists?.map(\.name).joined(separator: ", ") ?? "")
        }
    }
}

struct SpotifyCredentials: Codable, Sendable {
    let clientID: String
    let refreshToken: String

    private static let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "io.github.elytrx.fluentflyout.spotify",
        kSecAttrAccount as String: "library"
    ]

    static func load() throws -> Self? {
        var query = query
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw SpotifyLibraryError.keychain(status) }
        return try JSONDecoder().decode(Self.self, from: data)
    }

    func save() throws {
        let update = [kSecValueData as String: try JSONEncoder().encode(self)]
        let status = SecItemUpdate(Self.query as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            let addStatus = SecItemAdd(Self.query.merging(update) { _, new in new } as CFDictionary, nil)
            guard addStatus == errSecSuccess else { throw SpotifyLibraryError.keychain(addStatus) }
        } else if status != errSecSuccess {
            throw SpotifyLibraryError.keychain(status)
        }
    }

    static func remove() throws {
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw SpotifyLibraryError.keychain(status) }
    }
}
