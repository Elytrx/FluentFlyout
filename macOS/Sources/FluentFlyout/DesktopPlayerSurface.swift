import AppKit
import SwiftUI

enum DesktopLayout: String, CaseIterable {
    case album = "Album Cover"
    case vinyl = "Spinning Vinyl"
    case spectrum = "Sound Visualizer"
    case circle = "Audio Circle"

    var playbackLayout: PlaybackLayout {
        switch self {
        case .album: return .artwork
        case .vinyl: return .vinyl
        case .spectrum: return .spectrum
        case .circle: return .circle
        }
    }
}

struct DesktopPlayerSurface: View {
    @ObservedObject var model: FlyoutModel

    var body: some View {
        GeometryReader { geometry in
            let titleSize = min(36, max(13, geometry.size.width * 0.082))
            HStack(spacing: 5) {
                if model.desktopShowsVolume {
                    volumeRail(length: min(150, max(45, geometry.size.height * 0.51)))
                }
                VStack(spacing: 5) {
                    PlaybackStage(model: model, layout: model.desktopLayout.playbackLayout, compact: true)
                    caption(titleSize: titleSize)
                }
                .overlay { DesktopWindowDragLayer().accessibilityHidden(true) }
                if model.desktopShowsPlayback {
                    playbackRail
                }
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
        .overlay(alignment: .bottomTrailing) {
            DesktopWindowDragLayer(resize: true)
                .frame(width: 17, height: 17)
                .accessibilityHidden(true)
        }
    }

    private func caption(titleSize: CGFloat) -> some View {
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

    private func volumeRail(length: CGFloat) -> some View {
        VStack(spacing: 5) {
            Slider(value: Binding(get: { model.output?.level ?? 0 }, set: model.setVolume), in: 0...1) {
                Text("System volume")
            }
            .labelsHidden()
            .accessibilityLabel("System volume")
            .controlSize(.small)
            .frame(width: length)
            .rotationEffect(.degrees(-90))
            .frame(width: 24, height: length)
            .disabled(model.output?.canAdjust != true || model.output?.level == nil)
            let muted = model.output?.muted == true
            Button { model.toggleMute() } label: {
                Label(muted ? "Unmute" : "Mute", systemImage: muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .labelStyle(.iconOnly)
                    .frame(width: 24, height: 22)
                    .contentShape(Rectangle())
            }
            .disabled(model.output?.canMute != true || model.output?.muted == nil)
        }
        .buttonStyle(.plain)
        .shadow(color: .black.opacity(0.9), radius: 3, y: 1)
    }

    private var playbackRail: some View {
        VStack(spacing: 4) {
            transport("Previous track", icon: "backward.end.fill", command: .previous)
            let playing = model.track?.isPlaying == true
            transport(playing ? "Pause" : "Play", icon: playing ? "pause.fill" : "play.fill", command: .playPause)
            transport("Next track", icon: "forward.end.fill", command: .next)
        }
        .buttonStyle(.plain)
        .disabled(model.track == nil || model.commandInProgress)
        .shadow(color: .black.opacity(0.9), radius: 3, y: 1)
    }

    private func transport(_ title: String, icon: String, command: PlaybackCommand) -> some View {
        Button { model.perform(command) } label: {
            Label(title, systemImage: icon)
                .labelStyle(.iconOnly)
                .frame(width: 26, height: 25)
                .contentShape(Rectangle())
        }
    }
}

private struct DesktopWindowDragLayer: NSViewRepresentable {
    var resize = false
    func makeNSView(context: Context) -> DragView {
        let view = DragView()
        view.resize = resize
        return view
    }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        private var resizing: (frame: NSRect, mouse: NSPoint)?
        var resize = false

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func resetCursorRects() {
            addCursorRect(bounds, cursor: resize ? .crosshair : .openHand)
        }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if resize {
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
