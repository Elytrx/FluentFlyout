import AppKit
import SwiftUI

@MainActor
final class DesktopPlayer: NSObject, NSWindowDelegate {
    static let minimumSize = NSSize(width: 250, height: 195)
    private static let defaultSize = NSSize(width: 360, height: 300)
    private let defaults: UserDefaults
    private let panel: NSPanel

    var isVisible: Bool { panel.isVisible }

    init(model: FlyoutModel, defaults: UserDefaults) {
        self.defaults = defaults
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        super.init()
        panel.title = "Desktop Player"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.titlebarAppearsTransparent = true
        panel.backgroundColor = NSColor(srgbRed: 0.08, green: 0.09, blue: 0.11, alpha: 1)
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let content = NSHostingController(rootView: FlyoutView(model: model, desktop: true))
        content.sizingOptions = []
        panel.contentViewController = content
        panel.contentMinSize = Self.minimumSize
        panel.contentMaxSize = NSSize(width: 960, height: 740)
        restoreFrame()
        panel.delegate = self
    }

    func toggle() {
        if panel.isVisible {
            panel.close()
        } else {
            show()
        }
    }

    func show() {
        restoreFrame()
        panel.orderFrontRegardless()
        defaults.set(true, forKey: "desktopPlayerVisible")
    }

    func reset() {
        defaults.removeObject(forKey: "desktopPlayerFrame")
        restoreFrame()
        saveFrame()
    }

    func windowDidMove(_ notification: Notification) { saveFrame() }
    func windowDidResize(_ notification: Notification) { saveFrame() }
    func windowWillClose(_ notification: Notification) {
        saveFrame()
        defaults.set(false, forKey: "desktopPlayerVisible")
    }

    private func saveFrame() {
        defaults.set(NSStringFromRect(panel.frame), forKey: "desktopPlayerFrame")
    }

    private func restoreFrame() {
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let main = NSScreen.main?.visibleFrame ?? screens.first else { return }
        let frameSize = panel.frameRect(forContentRect: NSRect(origin: .zero, size: Self.defaultSize)).size
        let initial = NSRect(x: main.maxX - frameSize.width - 28, y: main.minY + 32,
                             width: frameSize.width, height: frameSize.height)
        let savedFrame = defaults.string(forKey: "desktopPlayerFrame").map(NSRectFromString) ?? initial
        let minimum = panel.frameRect(forContentRect: NSRect(origin: .zero, size: Self.minimumSize)).size
        let frame = Self.fit(savedFrame.isEmpty ? initial : savedFrame, screens: screens, fallback: main, minimum: minimum)
        panel.setFrame(frame, display: false)
    }

    nonisolated static func fit(_ frame: NSRect, screens: [NSRect], fallback: NSRect, minimum: NSSize) -> NSRect {
        let best = screens.max {
            let first = frame.intersection($0)
            let second = frame.intersection($1)
            return first.width * first.height < second.width * second.height
        }
        let screen = best.flatMap { $0.intersects(frame) ? $0 : nil } ?? fallback
        let width = min(max(frame.width, minimum.width), screen.width)
        let height = min(max(frame.height, minimum.height), screen.height)
        return NSRect(x: min(max(frame.minX, screen.minX), screen.maxX - width),
                      y: min(max(frame.minY, screen.minY), screen.maxY - height),
                      width: width, height: height)
    }
}
