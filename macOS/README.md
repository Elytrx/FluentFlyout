# Flow

Flow is a native macOS port of FluentFlyout for macOS 13 Ventura or later. Double-click **Flow.app** in Finder or on your Desktop to open the full-screen Now Playing display. The waveform icon opens the menu-bar widget.

## Build and run

Install Apple's Command Line Tools or Xcode. From the repository root:

```sh
./macOS/build-app.sh
open macOS/.build/Flow.app
```

Pass `debug` to the build script for a debug build. The script builds for your Mac and signs the bundle locally. macOS may ask you to reconnect players after a rebuild. The bundle needs Developer ID signing and notarization before public distribution.

1. Start playback in the Music or Spotify desktop app.
2. Choose **Connect** in Now Playing or the menu-bar widget and allow the macOS Automation request.
3. Use **Settings** in either view to select a player and adjust your preferences. Turn off **Open Now Playing on Launch** for a menu-bar-only startup.

Automatic source selection prefers a playing app and retains the current source while it is playing. The dark glass player shows album art, picks up an accent from colorful covers, and includes playback and seek controls. Track changes in the selected player show a brief flyout when the popover is closed. The volume controls act on the current macOS output device when that device exposes adjustable volume or mute.

## Desktop Player

Turn on **Show Desktop Player** in **Settings → Desktop**. **Desktop Player Layout** lets you choose album art, vinyl, or the audio spectrum. **Album Cover Effect** and **Vinyl Effect** in **Playback** apply across the Desktop Player, Now Playing, and live wallpaper. The player is transparent by default. Turn on **Show Wallpaper Behind Player** for an animated background, and use **Text Shadow Strength** and **Text Shadow Softness** to tune the caption. It floats across Spaces, including supported full-screen spaces. Drag the player to move it, or drag its lower-right corner or use **Desktop Player Size** to resize it. Flow remembers the size and position. Use **Reset Size & Position** to return to the defaults.

## Now Playing Display

Now Playing opens at startup by default. You can also open it from the menu-bar widget’s **Settings**. **Settings** opens a large sheet in Now Playing and a separate window from the menu-bar widget. The **Layout** selector offers **Spectrum**, **Album Cover**, **Spinning Vinyl**, and **Audio Circle**. Audio Circle bends a continuous glowing rim using the live audio spectrum and adds an inner mesh. When the layout or background reacts to audio, the waveform button starts or stops audio analysis. The vinyl record spins during playback and respects Reduce Motion. Press **Escape** to close the display.

In Now Playing, select **Settings → Lyrics Source → Automatic** to show lyrics. Use **Lyrics Side** to pick the left or right side. The perspective of the entire lyrics panel follows the selected side. Timed lyrics highlight the current line, while untimed lyrics can be scrolled manually. **Lyrics & Desktop Font** lets you search your installed fonts and choose one for the lyrics and Desktop Player text. **Music Library Only** uses lyrics stored in Music. **Automatic** also looks for lyrics in [LRCLIB](https://lrclib.net/docs) using the title, artist, album, and duration. Lyrics availability varies by song. This lookup is independent of Spotify Premium.

The display runs in the unlocked desktop session. The secure macOS Lock Screen is managed by Apple’s login window and has no public interface for this custom widget. [Apple’s Lock Screen settings](https://support.apple.com/guide/mac-help/mh11784/mac)

In **Settings → Lyrics**, turn off **Show Lyrics Box** for shadowed text over a transparent background. Turn on **Show Lyrics on Wallpaper** to add lyrics on the selected side of the live wallpaper with the same typography and perspective.

## Sound visualizer

The shared visualizer starts when you open an audio-reactive Now Playing layout or enable one for the wallpaper or Desktop Player. Use the waveform button in Now Playing or the spectrum strip in the menu-bar popover to start or stop it. On macOS 14.2 and later, grant [system audio recording access](https://support.apple.com/guide/mac-help/mchld6aa7d23/mac) to the copy of Flow you open. Older versions use Screen & System Audio Recording access. In **Settings → Visualizer Colors**, choose **Album Cover** to sample colors from the artwork, **Track Colors** for a stable color palette per song, or **Rainbow** for a fixed palette. If artwork is unavailable, **Album Cover** uses track colors until it loads.

The visualizer reads audio playing on your Mac, including Spotify Free, and processes it locally in memory. It takes no screenshots, uses no microphone, and saves no audio. This works independently of the Spotify Library’s developer sign-in. Demo mode animates the spectrum without requesting audio access.

Adjust **Artwork Bar Thickness** and **Artwork Bar Curviness** in **Settings → Playback** for the bars around album art or vinyl. **Album Cover Roundness** goes from square to circular and keeps the progress ring and spectrum aligned with that shape. In **Settings → Desktop**, show or hide the vertical system-volume slider on the left and playback buttons on the right independently.

## Wallpaper

Open **Settings → Wallpaper** to browse the thumbnail gallery and preview the selected style. Choose **Wallpaper & Now Playing** or **Desktop Player**, then click a thumbnail. Use **Motion Speed** to set a shared speed for animated wallpapers from **Paused** to **3×**.

Enable **Show on Desktop** to display the wallpaper behind your windows and desktop icons while Flow runs. Use **Wallpaper Layout** to select a spectrum, album cover, spinning vinyl, or Audio Circle. Turn off **Show Artwork and Track Caption** to hide the cover or vinyl and the track title and artist. Wallpaper lyrics are controlled in **Settings → Lyrics**.

Clouds drift in **Cloud Ribbons**, **Sunlit Meadow**, **Forest Citadel**, **Starlit Causeway**, **Liquid Chrome**, and **Glass Meadow**. Bubbles bob in **Glass Meadow** and **Glass Stars**. **Neon Mesh** and the procedural styles also animate. **Grain Orbs**, **Thermal Flow**, and **Prism Folds** are still.

Match the current song’s colors or choose your own primary and secondary colors. To see the artwork’s original palette, turn off **Match Song Colors** and choose **Restore Preset Colors**. For animated styles, use **React to Music**, **React To**, and **Reaction Strength** to control the audio response. Motion respects Reduce Motion.

## Spotify Library

1. Open the [Spotify Developer Dashboard](https://developer.spotify.com/dashboard) and create a personal Web API app. Spotify requires Premium for the owner of a Development Mode app. If you use someone else’s developer app, its owner must allow your Spotify account.
2. In the developer app settings, add `io.github.elytrx.fluentflyout://spotify/callback` as an exact redirect URI.
3. Open **Spotify Library…** from Flow’s **Settings**, paste the developer app’s **Client ID**, and choose **Connect with Spotify**. Sign in and approve the requested read access in your browser.
4. Browse **Playlists**, **Liked Songs**, or search by song or artist. Use a track’s play button to start it in the Spotify desktop app. The first play may require macOS Automation permission. Play a playlist track to start playback in that playlist’s context.

The library uses Spotify’s authorization code flow with PKCE and stores the refresh credential in your macOS Keychain. You can remove the local credential using **Disconnect Spotify**. Spotify returns your playlist list but restricts track browsing to playlists you own or collaborate on. [Spotify developer access](https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security) · [Spotify playlist item access](https://developer.spotify.com/documentation/web-api/reference/get-playlists-items)

## Demo mode

To try the interface with sample tracks, quit Flow and run:

```sh
open macOS/.build/Flow.app --args --demo
```

Demo mode opens Now Playing by default, includes sample lyrics and playlists, and skips Automation, system volume access, and online lookup.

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
