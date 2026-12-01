import AppKit
import AuthenticationServices
import SwiftUI

@MainActor
final class SpotifyLibrary: NSObject, ObservableObject, ASWebAuthenticationPresentationContextProviding {
    @Published private(set) var section: SpotifySection = .playlists
    @Published private(set) var page = SpotifyPage()
    @Published private(set) var busy = false
    @Published private(set) var playingURI: String?
    @Published private(set) var error: String?
    @Published private(set) var playbackMessage: String?
    @Published private var credentials: SpotifyCredentials?

    private let model: FlyoutModel
    private let demo: Bool
    private var access: (token: String, expiresAt: Date)?
    private var authSession: ASWebAuthenticationSession?
    private var requestOffset = 0
    weak var window: NSWindow?

    var connected: Bool { credentials != nil || demo }

    init(model: FlyoutModel, demo: Bool) {
        self.model = model
        self.demo = demo
        super.init()
        if !demo {
            do { credentials = try SpotifyCredentials.load() }
            catch { self.error = error.localizedDescription }
        }
    }

    func connect(clientID: String) {
        guard !connected, !busy, window != nil else { return }
        let clientID = clientID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard clientID.utf8.count == 32, clientID.utf8.allSatisfy({
            (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
        }) else {
            error = SpotifyLibraryError.invalidClientID.localizedDescription
            return
        }
        let auth = SpotifyAPI.AuthorizationRequest(clientID: clientID)
        let completion: ASWebAuthenticationSession.CompletionHandler = { [weak self] url, failure in
            Task { @MainActor in await self?.finishSignIn(auth, callback: url, failure: failure) }
        }
        let session: ASWebAuthenticationSession
        if #available(macOS 14.4, *) {
            session = ASWebAuthenticationSession(url: auth.url, callback: .customScheme(SpotifyAPI.callbackScheme),
                                                 completionHandler: completion)
        } else {
            session = ASWebAuthenticationSession(url: auth.url, callbackURLScheme: SpotifyAPI.callbackScheme,
                                                 completionHandler: completion)
        }
        session.presentationContextProvider = self
        authSession = session
        busy = true
        error = nil
        if !session.start() {
            authSession = nil
            busy = false
            error = "Couldn’t open Spotify sign-in."
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window ?? ASPresentationAnchor()
    }

    func disconnect() {
        guard !busy, !demo else { return }
        do {
            try SpotifyCredentials.remove()
            credentials = nil
            access = nil
            page = SpotifyPage()
            section = .playlists
            error = nil
            playbackMessage = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    func open(_ section: SpotifySection) {
        guard connected, !busy else { return }
        self.section = section
        page = SpotifyPage()
        playbackMessage = nil
        load(offset: 0)
    }

    func loadMore() {
        if let offset = page.nextOffset { load(offset: offset) }
    }

    func retry() { load(offset: requestOffset) }

    func play(_ song: SpotifySong) {
        guard playingURI == nil else { return }
        playbackMessage = nil
        let context: String?
        if case let .playlist(playlist) = section { context = playlist.uri } else { context = nil }
        if demo {
            playbackMessage = "Selected \(song.name) in demo mode."
            return
        }
        playingURI = song.uri
        Task {
            defer { playingURI = nil }
            do {
                try await AppleEventMedia().playSpotifyTrack(song.uri, context: context)
                await model.refresh()
                playbackMessage = "Playing \(song.name) in Spotify."
            } catch {
                playbackMessage = error.localizedDescription
            }
        }
    }

    private func finishSignIn(_ auth: SpotifyAPI.AuthorizationRequest, callback: URL?, failure: Error?) async {
        defer { authSession = nil }
        do {
            if let failure { throw failure }
            guard let callback else { throw SpotifyLibraryError.invalidCallback }
            let token = try await SpotifyAPI.exchange(auth, code: auth.code(from: callback))
            guard let refresh = token.refreshToken else { throw SpotifyLibraryError.notAuthorized }
            let credentials = SpotifyCredentials(clientID: auth.clientID, refreshToken: refresh)
            try credentials.save()
            self.credentials = credentials
            setAccess(token)
            busy = false
            open(.playlists)
        } catch {
            busy = false
            if (error as? ASWebAuthenticationSessionError)?.code != .canceledLogin {
                self.error = error.localizedDescription
            }
        }
    }

    private func load(offset: Int) {
        guard connected, !busy else { return }
        error = nil
        requestOffset = offset
        if demo {
            page = demoPage()
            return
        }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await fetch(offset: offset)
                page.playlists.append(contentsOf: result.playlists)
                page.songs.append(contentsOf: result.songs)
                page.nextOffset = result.nextOffset
            } catch SpotifyLibraryError.http(403) {
                if case .playlist = section {
                    error = "Spotify only shares tracks from playlists you own or collaborate on."
                } else {
                    error = SpotifyLibraryError.http(403).localizedDescription
                }
            } catch {
                self.error = error.localizedDescription
            }
        }
    }

    private func fetch(offset: Int) async throws -> SpotifyPage {
        let token = try await accessToken()
        do {
            return try await SpotifyAPI.page(section, offset: offset, accessToken: token)
        } catch SpotifyLibraryError.notAuthorized {
            access = nil
            let refreshed = try await accessToken()
            return try await SpotifyAPI.page(section, offset: offset, accessToken: refreshed)
        }
    }

    private func accessToken() async throws -> String {
        if let access, access.expiresAt > Date() { return access.token }
        guard let credentials else { throw SpotifyLibraryError.notAuthorized }
        let token = try await SpotifyAPI.refresh(credentials)
        if let rotated = token.refreshToken, rotated != credentials.refreshToken {
            let update = SpotifyCredentials(clientID: credentials.clientID, refreshToken: rotated)
            try update.save()
            self.credentials = update
        }
        setAccess(token)
        return token.accessToken
    }

    private func setAccess(_ token: SpotifyAPI.Token) {
        access = (token.accessToken, Date().addingTimeInterval(max(0, token.expiresIn - 45)))
    }

    private func demoPage() -> SpotifyPage {
        let songs = [
            SpotifySong(uri: "demo:1", name: "A Walk at Dusk", artist: "Harbor Static"),
            SpotifySong(uri: "demo:2", name: "Blue Hour", artist: "Harbor Static"),
            SpotifySong(uri: "demo:3", name: "Night Ferry", artist: "Coastline Radio")
        ]
        switch section {
        case .playlists: return SpotifyPage(playlists: [.init(id: "demo", name: "Evening Mix")])
        case let .search(query):
            return SpotifyPage(songs: songs.filter {
                $0.name.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
            })
        case .saved, .playlist: return SpotifyPage(songs: songs)
        }
    }
}

struct SpotifyLibraryView: View {
    @ObservedObject var library: SpotifyLibrary
    let demo: Bool
    @State private var clientID = ""
    @State private var search = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if library.connected {
                toolbar
                Divider()
                results
                if let message = library.playbackMessage {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
            } else {
                connect
            }

            if let error = library.error {
                HStack {
                    Text(error).font(.callout).foregroundStyle(.secondary)
                    if library.connected { Button("Retry") { library.retry() } }
                }
            }
        }
        .padding(18)
        .frame(minWidth: 420, minHeight: 320, alignment: .topLeading)
        .background(Color(red: 0.085, green: 0.094, blue: 0.11))
        .environment(\.colorScheme, .dark)
        .tint(.mint)
        .task {
            if library.connected, library.page.playlists.isEmpty, library.page.songs.isEmpty, library.error == nil {
                library.open(library.section)
            }
        }
    }

    private var connect: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Connect Spotify").font(.title2.weight(.semibold))
            Text("Use a Spotify developer app to browse your playlists and saved songs.")
            Link("Open Spotify Developer Dashboard", destination: URL(string: "https://developer.spotify.com/dashboard")!)
            LabeledContent("Redirect URI") {
                Text(SpotifyAPI.redirectURI).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
            }
            TextField("Spotify Client ID", text: $clientID)
                .textFieldStyle(.roundedBorder)
                .onSubmit { library.connect(clientID: clientID) }
            Button(library.busy ? "Connecting…" : "Connect with Spotify") { library.connect(clientID: clientID) }
                .buttonStyle(.borderedProminent)
                .disabled(library.busy || clientID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var toolbar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button("Playlists") { library.open(.playlists) }
                Button("Liked Songs") { library.open(.saved) }
                Spacer()
                if !demo {
                    Menu {
                        Button("Disconnect Spotify") { library.disconnect() }
                    } label: {
                        Label("Spotify account", systemImage: "person.crop.circle")
                            .labelStyle(.iconOnly)
                    }
                    .fixedSize()
                }
            }
            HStack {
                TextField("Search songs or artists", text: $search)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(runSearch)
                Button("Search", action: runSearch).disabled(search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .buttonStyle(LibraryToolbarButtonStyle())
        .disabled(library.busy)
    }

    private var results: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(heading).font(.headline).lineLimit(1)
                Spacer()
                if library.busy { ProgressView().controlSize(.small) }
            }
            List {
                ForEach(Array(library.page.playlists.enumerated()), id: \.offset) { _, playlist in
                    HStack {
                        Button {
                            library.open(.playlist(playlist))
                        } label: {
                            Label(playlist.name, systemImage: "music.note.list")
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(library.busy)
                        if !demo {
                            Link(destination: playlist.url) {
                                Label("Open \(playlist.name) in Spotify", systemImage: "arrow.up.right.square")
                                    .labelStyle(.iconOnly)
                            }
                        }
                    }
                }
                ForEach(Array(library.page.songs.enumerated()), id: \.offset) { _, song in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.name).lineLimit(1)
                            Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        if !demo {
                            Link(destination: song.url) {
                                Label("Open \(song.name) in Spotify", systemImage: "arrow.up.right.square")
                                    .labelStyle(.iconOnly)
                            }
                        }
                        Button {
                            library.play(song)
                        } label: {
                            Label("Play \(song.name)", systemImage: "play.fill").labelStyle(.iconOnly)
                        }
                        .disabled(library.playingURI != nil)
                    }
                }
                if library.page.nextOffset != nil {
                    Button("Load more") { library.loadMore() }.disabled(library.busy)
                }
                if !library.busy, library.error == nil, library.page.songs.isEmpty, library.page.playlists.isEmpty {
                    Text("No results").foregroundStyle(.secondary)
                }
            }
            .listStyle(.inset)
        }
    }

    private var heading: String {
        switch library.section {
        case .playlists: return "Your Playlists"
        case let .playlist(playlist): return playlist.name
        case .saved: return "Liked Songs"
        case let .search(query): return "Results for \(query)"
        }
    }

    private func runSearch() {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty { library.open(.search(query)) }
    }
}

private struct LibraryToolbarButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.white.opacity(configuration.isPressed ? 0.18 : 0.09), in: RoundedRectangle(cornerRadius: 6))
            .opacity(enabled ? 1 : 0.55)
    }
}
