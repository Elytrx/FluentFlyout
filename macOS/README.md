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

To try the interface with sample tracks, quit FluentFlyout and run:

```sh
open macOS/.build/FluentFlyout.app --args --demo
```

Demo mode opens the popover on launch and skips Automation and system volume access. Use it to check play/pause, previous/next, and seeking without a music app.

## Port scope

| Windows feature | macOS implementation |
| --- | --- |
| Media flyout and taskbar widget | Menu bar popover with an optional track title |
| Playback controls and metadata | Apple Events for the Music and Spotify desktop apps |
| Track flyout | Native floating panel after the selected player's track changes |
| System volume | Core Audio controls for the default output |
| Browser and other player sessions, media-key activation, queue preview, shuffle/repeat, lock-key indicators, and per-app mixer | Future work |

The Music and Spotify integrations require per-app Automation access. Review or change access in **System Settings → Privacy & Security → Automation**. Music cover art comes from the Music app. Spotify cover art is retrieved from Spotify's image CDN. Playback polling runs locally.

The macOS target uses SwiftUI for its views and AppKit for the menu bar popover and floating panel. It shares the fork's [GPL-3.0 license](../LICENSE).
