import AppKit
import SwiftUI

enum DesktopLayout: String, CaseIterable {
    case album = "Album Cover"
    case vinyl = "Spinning Vinyl"
    case spectrum = "Sound Visualizer"

    var playbackLayout: PlaybackLayout {
        switch self {
        case .album: return .artwork
        case .vinyl: return .vinyl
        case .spectrum: return .spectrum
        }
    }
}

struct DesktopPlayerSurface: View {
    @ObservedObject var model: FlyoutModel

    var body: some View {
        GeometryReader { geometry in
            let titleSize = min(36, max(13, geometry.size.width * 0.082))
            VStack(spacing: 5) {
                PlaybackStage(model: model, layout: model.desktopLayout.playbackLayout, compact: true)
                VStack(spacing: 5) {
                    Text(verbatim: model.track?.title ?? "Nothing playing")
                        .font(PlaybackTypeface.font(model.playbackTypeface, size: titleSize, bold: true))
                        .lineLimit(2)
                    if let artist = model.track?.artist, !artist.isEmpty {
                        Text(verbatim: artist)
                            .font(PlaybackTypeface.font(model.playbackTypeface, size: max(11, titleSize * 0.68)))
                            .lineLimit(1)
                    }
                }
                .shadow(color: .black.opacity(model.desktopShadowStrength),
                        radius: model.desktopShadowBlur * 0.4, y: model.desktopShadowBlur * 0.2)
                .shadow(color: .black.opacity(model.desktopShadowStrength),
                        radius: model.desktopShadowBlur, y: model.desktopShadowBlur * 0.4)
            }
            .padding(8)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
        }
        .background {
            if model.desktopShowsWallpaper {
                ConfiguredWallpaper(model: model, style: model.desktopWallpaperStyle)
                    .clipShape(RoundedRectangle(cornerRadius: 17))
            }
        }
        .overlay { DesktopWindowDragLayer().accessibilityHidden(true) }
    }

}

private struct DesktopWindowDragLayer: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        private var resizing: (frame: NSRect, mouse: NSPoint)?
        private var resizeCorner: NSRect {
            NSRect(x: bounds.maxX - 19, y: bounds.minY, width: 19, height: 19)
        }

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: .openHand)
            addCursorRect(resizeCorner, cursor: .crosshair)
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if resizeCorner.contains(convert(event.locationInWindow, from: nil)) {
                resizing = (window.frame, NSEvent.mouseLocation)
            } else {
                window.performDrag(with: event)
            }
        }

        override func mouseDragged(with event: NSEvent) {
            guard let window, let start = resizing else { return }
            let mouse = NSEvent.mouseLocation
            let width = min(window.maxSize.width, max(window.minSize.width, start.frame.width + mouse.x - start.mouse.x))
            let height = min(window.maxSize.height, max(window.minSize.height, start.frame.height + start.mouse.y - mouse.y))
            window.setFrame(NSRect(x: start.frame.minX, y: start.frame.maxY - height, width: width, height: height),
                            display: true)
        }

        override func mouseUp(with event: NSEvent) { resizing = nil }
    }
}
