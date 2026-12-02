import AppKit
import CoreServices

struct AppleEventMedia: MediaProviding {
    func status(of player: Player) async -> PlayerStatus {
        await Task.detached(priority: .utility) {
            guard let session = Session(player) else { return .closed }
            switch session.permission(prompt: false) {
            case noErr: break
            case OSStatus(errAEEventWouldRequireUserConsent): return .needsPermission
            case OSStatus(errAEEventNotPermitted): return .denied
            default: return .unavailable
            }

            do {
                return try session.readTrack().map(PlayerStatus.active) ?? .idle
            } catch {
                return .unavailable
            }
        }.value
    }

    func requestPermission(for player: Player) async {
        await Task.detached {
            _ = Session(player)?.permission(prompt: true)
        }.value
    }

    func perform(_ command: PlaybackCommand, on track: Track.Key) async throws {
        try await Task.detached {
            guard let session = Session(track.player) else { throw PlaybackError.playerClosed }
            try session.perform(command, on: track)
        }.value
    }

    func cover(for track: Track.Key) async -> Cover? {
        await Task.detached(priority: .utility) {
            try? Session(track.player)?.readCover(for: track)
        }.value
    }

    func lyrics(for track: Track.Key) async -> String? {
        guard track.player == .music else { return nil }
        return await Task.detached(priority: .utility) {
            try? Session(.music)?.readLyrics(for: track)
        }.value
    }

    @MainActor
    func playSpotifyTrack(_ uri: String, context: String?) async throws {
        let identifier = Player.spotify.bundleIdentifier
        if NSRunningApplication.runningApplications(withBundleIdentifier: identifier).isEmpty {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else {
                throw SpotifyLibraryError.spotifyMissing
            }
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.activates = false
            do {
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: configuration)
            } catch {
                throw SpotifyLibraryError.playerUnavailable
            }
        }
        try await Task.detached {
            guard let session = Session(.spotify) else { throw SpotifyLibraryError.playerUnavailable }
            guard session.permission(prompt: true, suite: "spfy", event: "PCtx") == noErr else {
                throw SpotifyLibraryError.automationDenied
            }
            do {
                try session.playSpotifyTrack(uri, context: context)
            } catch {
                throw SpotifyLibraryError.playerUnavailable
            }
        }.value
    }
}

private struct Session {
    typealias Descriptor = NSAppleEventDescriptor

    let player: Player
    let target: Descriptor
    let currentTrack = property("pTrk")

    init?(_ player: Player) {
        guard let running = NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleIdentifier)
            .first(where: { !$0.isTerminated }) else { return nil }
        self.player = player
        // A process target cannot relaunch a player that quits between polls.
        self.target = Descriptor(processIdentifier: running.processIdentifier)
    }

    func permission(prompt: Bool, suite: String = "core", event: String = "getd") -> OSStatus {
        AEDeterminePermissionToAutomateTarget(target.aeDesc, code(suite), code(event), prompt)
    }

    func readTrack() throws -> Track? {
        let state = try read("pPlS")?.enumCodeValue
        guard state == code("kPSP") || state == code("kPSp") else { return nil }
        guard let identifier = try trackIdentifier(),
              let title = try read("pnam", of: currentTrack)?.stringValue,
              !title.isEmpty else { return nil }

        let artist = (try? read("pArt", of: currentTrack)?.stringValue) ?? ""
        let album = (try? read("pAlb", of: currentTrack)?.stringValue) ?? ""
        let duration = (try? read("pDur", of: currentTrack)?.doubleValue) ?? 0
        let position = (try? read("pPos")?.doubleValue) ?? 0
        // Spotify returns milliseconds for track duration and seconds for position.
        let seconds = player == .spotify ? duration / 1_000 : duration
        guard try trackIdentifier() == identifier else { return nil }
        return Track(
            key: .init(player: player, identifier: identifier),
            title: title, artist: artist, album: album,
            duration: seconds.isFinite ? max(0, seconds) : 0,
            position: position.isFinite ? max(0, position) : 0,
            isPlaying: state == code("kPSP")
        )
    }

    func perform(_ command: PlaybackCommand, on track: Track.Key) throws {
        guard try trackIdentifier() == track.identifier else { throw PlaybackError.trackChanged }
        let suite = player == .music ? "hook" : "spfy"
        switch command {
        case .previous:
            _ = try send(suite, "Prev")
        case .playPause:
            _ = try send(suite, "PlPs")
        case .next:
            _ = try send(suite, "Next")
        case let .seek(seconds):
            _ = try send("core", "setd", object: property("pPos"), value: Descriptor(double: seconds))
        }
    }

    func playSpotifyTrack(_ uri: String, context: String?) throws {
        _ = try send("spfy", "PCtx", object: .init(string: uri), context: context, timeout: 8)
    }

    func readCover(for track: Track.Key) throws -> Cover? {
        guard try trackIdentifier() == track.identifier else { return nil }
        let cover: Cover
        switch player {
        case .music:
            let artwork = objectSpecifier("cArt", form: "indx", key: Descriptor(int32: 1), in: currentTrack)
            guard let data = try read("pRaw", of: artwork)?.data, !data.isEmpty else { return nil }
            cover = .bytes(data)
        case .spotify:
            guard let address = try read("aUrl", of: currentTrack)?.stringValue,
                  let url = URL(string: address), url.scheme == "https",
                  let host = url.host, host.hasSuffix(".scdn.co") else { return nil }
            cover = .remote(url)
        }
        return try trackIdentifier() == track.identifier ? cover : nil
    }

    func readLyrics(for track: Track.Key) throws -> String? {
        guard try trackIdentifier() == track.identifier else { return nil }
        let lyrics = try? read("pLyr", of: currentTrack)?.stringValue
        return try trackIdentifier() == track.identifier ? lyrics : nil
    }

    private func trackIdentifier() throws -> String? {
        try read(player == .music ? "pPIS" : "ID  ", of: currentTrack)?.stringValue
    }

    private func read(_ name: String, of object: Descriptor = .null()) throws -> Descriptor? {
        try send("core", "getd", object: property(name, of: object))
    }

    private func send(
        _ suite: String, _ command: String, object: Descriptor? = nil, value: Descriptor? = nil,
        context: String? = nil, timeout: TimeInterval = 1
    ) throws -> Descriptor? {
        let event = Descriptor(
            eventClass: code(suite), eventID: code(command), targetDescriptor: target,
            returnID: AEReturnID(kAutoGenerateReturnID), transactionID: AETransactionID(kAnyTransactionID)
        )
        if let object {
            event.setParam(object, forKeyword: AEKeyword(keyDirectObject))
        }
        if let value {
            event.setParam(value, forKeyword: AEKeyword(keyAEData))
        }
        if let context {
            event.setParam(.init(string: context), forKeyword: code("cotx"))
        }
        let noPrompt = NSAppleEventDescriptor.SendOptions(rawValue: UInt(kAEDoNotPromptForUserConsent))
        let reply = try event.sendEvent(options: [.waitForReply, .neverInteract, noPrompt], timeout: timeout)
        if let error = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value, error != 0 {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(error))
        }
        return reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject))
    }
}

private func property(_ name: String, of container: NSAppleEventDescriptor = .null()) -> NSAppleEventDescriptor {
    objectSpecifier("prop", form: "prop", key: NSAppleEventDescriptor(typeCode: code(name)), in: container)
}

private func objectSpecifier(
    _ desiredClass: String, form: String, key: NSAppleEventDescriptor, in container: NSAppleEventDescriptor
) -> NSAppleEventDescriptor {
    let record = NSAppleEventDescriptor.record()
    record.setDescriptor(.init(typeCode: code(desiredClass)), forKeyword: AEKeyword(keyAEDesiredClass))
    record.setDescriptor(.init(enumCode: code(form)), forKeyword: AEKeyword(keyAEKeyForm))
    record.setDescriptor(key, forKeyword: AEKeyword(keyAEKeyData))
    record.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
    return record.coerce(toDescriptorType: DescType(typeObjectSpecifier)) ?? .null()
}

private func code(_ fourCharacters: String) -> OSType {
    fourCharacters.utf8.reduce(0) { ($0 << 8) | OSType($1) }
}
