import AppKit
import SwiftUI

@MainActor
final class VisualizerWallpaper {
    private let model: FlyoutModel
    private var windows: [CGDirectDisplayID: NSWindow] = [:]

    init(model: FlyoutModel) { self.model = model }

    func show() {
        var current: [CGDirectDisplayID: NSWindow] = [:]
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
            else { continue }
            let id = number.uint32Value
            let window = windows.removeValue(forKey: id) ?? makeWindow(frame: screen.frame)
            window.setFrame(screen.frame, display: true)
            if !window.isVisible { window.orderFrontRegardless() }
            current[id] = window
        }
        hide()
        windows = current
    }

    func hide() {
        for window in windows.values { window.orderOut(nil) }
        windows.removeAll()
    }

    private func makeWindow(frame: NSRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: .borderless, backing: .buffered, defer: false)
        // Above the system wallpaper and below Finder desktop icons.
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.backgroundColor = .black
        let content = NSHostingController(rootView: VisualizerWallpaperView(model: model))
        content.sizingOptions = []
        window.contentViewController = content
        return window
    }
}

private struct VisualizerWallpaperView: View {
    @ObservedObject var model: FlyoutModel

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 20) {
                let showsLyrics = model.wallpaperShowsLyrics && model.lyricsMode != .off
                let lyricsWidth = min(660, geometry.size.width * 0.40)
                if showsLyrics, model.lyricsSide == .left { lyricsPanel(width: lyricsWidth) }
                Group {
                    if model.wallpaperShowsStage {
                        PlaybackStage(model: model, layout: model.wallpaperLayout)
                    } else {
                        Color.clear
                    }
                }
                .frame(maxWidth: .infinity)
                if showsLyrics, model.lyricsSide == .right { lyricsPanel(width: lyricsWidth) }
            }
                .padding(.horizontal, 24)
                .frame(height: geometry.size.height * 0.72)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .bottom) {
                    if model.wallpaperShowsArtwork, let track = model.track {
                        VStack(spacing: 5) {
                            Text(track.title)
                                .font(.system(size: min(64, max(24, geometry.size.width * 0.042)),
                                              weight: .medium, design: .serif))
                            if !track.artist.isEmpty {
                                Text(track.artist)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                        }
                        .lineLimit(1)
                        .shadow(color: .black.opacity(0.85), radius: 4, y: 2)
                        .shadow(color: .black.opacity(0.6), radius: 12, y: 2)
                        .padding(.horizontal, geometry.size.width * 0.05)
                        .padding(.bottom, geometry.size.height * 0.07)
                    }
                }
        }
        .foregroundStyle(.white)
        .background { ConfiguredWallpaper(model: model, style: model.wallpaperStyle) }
        .environment(\.colorScheme, .dark)
    }

    private func lyricsPanel(width: CGFloat) -> some View {
        NowPlayingLyrics(model: model, interactive: false)
            .id(model.track?.key)
            .id(model.lyricsMode)
            .frame(width: width)
    }
}
