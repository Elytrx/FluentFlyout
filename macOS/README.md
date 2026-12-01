# FluentFlyout for macOS

This is the first native macOS build of [FluentFlyout](https://github.com/Elytrx/FluentFlyout). It runs as a menu bar app on macOS 13 Ventura or later. Click the waveform icon to see playback information and control Apple Music or Spotify.

## Build and run

Install Apple's Command Line Tools or Xcode. From the repository root:

```sh
./macOS/build-app.sh
open macOS/.build/FluentFlyout.app
```

Pass `debug` to the build script for a debug build. The script builds for your Mac and signs the bundle locally. macOS may ask you to reconnect players after a rebuild. The bundle needs Developer ID signing and notarization before public distribution.

1. Start playback in the Music or Spotify desktop app.
2. Click the waveform in the menu bar, choose **Connect**, and allow the macOS Automation request.
3. Use the options menu to select a player, show the current title in the menu bar, or turn off track-change flyouts.

Automatic source selection prefers a playing app and retains the current source while it is playing. The dark glass player shows album art, picks up an accent from colorful covers, and includes playback and seek controls. Track changes in the selected player show a brief flyout when the popover is closed. The volume controls act on the current macOS output device when that device exposes adjustable volume or mute.

## Desktop Player

Choose **Desktop Player** from the waveform menu’s **…** menu. Drag the window by its title bar and resize it from any edge or corner. FluentFlyout saves the frame locally and keeps the widget within an available screen on reopening. Choose **Reset Player Size & Position** from the desktop player’s **…** menu to return it to the default position and size.

## Now Playing Display

Choose **Now Playing Display** from **…**. Its **Layout** selector offers **Spectrum**, **Album Cover & Edges**, and **Spinning Vinyl**. The waveform button starts or stops the spectrum in the first two layouts. The vinyl record spins during playback and respects Reduce Motion. Press **Escape** to close the display. This display runs in the unlocked desktop session. The secure macOS Lock Screen is managed by Apple’s login window and has no public interface for this custom widget. [Apple’s Lock Screen settings](https://support.apple.com/guide/mac-help/mh11784/mac)

## Sound visualizer

Click the slim spectrum strip in the Desktop Player or menu bar popover to start or stop the shared visualizer. Allow screen and system audio recording when macOS asks. If macOS asks you to reopen FluentFlyout, reopen it and click the strip again. In **… → Visualizer Colors**, choose **Album Cover** to sample colors from the artwork, **Track Colors** for a stable color palette per song, or **Rainbow** for a fixed palette. If artwork is unavailable, **Album Cover** uses track colors until it loads.

The visualizer reads audio playing on your Mac, including Spotify Free, and processes it locally in memory. It takes no screenshots, uses no microphone, and saves no audio. This works independently of the Spotify Library’s developer sign-in. Demo mode animates the spectrum without requesting audio access.

Enable **Live Visualizer Wallpaper** from **…** to show the current song on your desktop while FluentFlyout runs. Use **Wallpaper Layout** to select a spectrum, album cover with bars along all four edges, or spinning vinyl. The wallpaper and Now Playing remember their layouts independently. The wallpaper sits behind your windows and desktop icons and leaves your macOS wallpaper settings intact. Turn it off or quit FluentFlyout to reveal your regular wallpaper. To show the song title and cover, connect Music or Spotify in the menu bar widget.

## Spotify Library

1. Open the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard) and create a personal Web API app. Spotify requires Premium for the owner of a Development Mode app. If you use someone else’s developer app, its owner must allow your Spotify account.
2. In the developer app settings, add `io.github.elytrx.fluentflyout://spotify/callback` as an exact redirect URI.
3. Open **Spotify Library…** from FluentFlyout’s **…** menu, paste the developer app’s **Client ID**, and choose **Connect with Spotify**. Sign in and approve the requested read access in your browser.
4. Browse **Playlists**, **Liked Songs**, or search by song or artist. Use a track’s play button to start it in the Spotify desktop app. The first play may require macOS Automation permission. Play a playlist track to start playback in that playlist’s context.

The library uses Spotify’s authorization code flow with PKCE and stores the refresh credential in your macOS Keychain. You can remove the local credential using **Disconnect Spotify**. Spotify returns your playlist list but restricts track browsing to playlists you own or collaborate on. [Spotify developer access](https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security) · [Spotify playlist item access](https://developer.spotify.com/documentation/web-api/reference/get-playlists-items)

## Demo mode

To try the interface with sample tracks, quit FluentFlyout and run:

```sh
open macOS/.build/FluentFlyout.app --args --demo
```

Demo mode opens the popover on launch and skips Automation and system volume access. It includes sample playlists and songs in the Spotify Library and sends no Spotify requests.

## Port scope

| Windows feature | macOS implementation |
| --- | --- |
| Media flyout and taskbar widget | Menu bar popover and resizable floating desktop player |
| Playback controls and metadata | Apple Events for the Music and Spotify desktop apps |
| Track flyout | Native floating panel after the selected player's track changes |
| System volume | Core Audio controls for the default output |
| Browser and other player sessions, media-key activation, queue preview, shuffle/repeat, lock-key indicators, and per-app mixer | Future work |

The Music and Spotify integrations require per-app Automation access. Review or change access in **System Settings → Privacy & Security → Automation**. Music cover art comes from the Music app. Spotify cover art is retrieved from Spotify's image CDN. Playback polling runs locally.

The macOS target uses SwiftUI for its views and AppKit for the menu bar popover and floating panel. It shares the fork's [GPL-3.0 license](../LICENSE).
