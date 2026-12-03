import AppKit
import SwiftUI

@MainActor
final class DesktopPlayer: NSObject, NSWindowDelegate {
    static let minimumSize = NSSize(width: 128, height: 128)
    static let maximumSize = NSSize(width: 720, height: 740)
    static let defaultSize = NSSize(width: 225, height: 240)
    private let defaults: UserDefaults
    private let model: FlyoutModel
    private let panel: NSPanel

    var isVisible: Bool { panel.isVisible }

    init(model: FlyoutModel, defaults: UserDefaults) {
        self.defaults = defaults
        self.model = model
        panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: Self.defaultSize),
            styleMask: [.borderless, .resizable, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        super.init()
        panel.title = "Desktop Player"
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        let content = NSHostingController(rootView: DesktopPlayerSurface(model: model))
        content.sizingOptions = []
        panel.contentViewController = content
        panel.contentMinSize = Self.minimumSize
        panel.contentMaxSize = Self.maximumSize
        restoreFrame()
        panel.delegate = self
    }

    func show() {
        guard !panel.isVisible else { return }
        restoreFrame()
        panel.orderFrontRegardless()
    }

    func hide() { panel.orderOut(nil) }

    func reset() {
        defaults.removeObject(forKey: "desktopPlayerFrame")
        restoreFrame()
        saveFrame()
    }

    func windowDidMove(_ notification: Notification) { saveFrame() }
    func windowDidResize(_ notification: Notification) { saveFrame() }
    func resize(width: CGFloat) {
        let frame = panel.frame
        let width = min(Self.maximumSize.width, max(Self.minimumSize.width, width))
        let height = min(Self.maximumSize.height, max(Self.minimumSize.height, frame.height * width / frame.width))
        place(NSRect(x: frame.minX, y: frame.maxY - height, width: width, height: height))
        saveFrame()
    }

    private func saveFrame() {
        defaults.set(NSStringFromRect(panel.frame), forKey: "desktopPlayerFrame")
        model.recordDesktopPlayerWidth(panel.frame.width)
    }

    private func restoreFrame() {
        guard let main = NSScreen.main?.visibleFrame else { return }
        let frameSize = Self.defaultSize
        let initial = NSRect(x: main.maxX - frameSize.width - 28, y: main.minY + 32,
                             width: frameSize.width, height: frameSize.height)
        let savedFrame = defaults.string(forKey: "desktopPlayerFrame").map(NSRectFromString) ?? initial
        place(savedFrame.isEmpty ? initial : savedFrame)
    }

    private func place(_ proposed: NSRect) {
        let screens = NSScreen.screens.map(\.visibleFrame)
        guard let fallback = NSScreen.main?.visibleFrame ?? screens.first else { return }
        let bounded = NSRect(x: proposed.minX, y: proposed.minY,
                             width: min(proposed.width, Self.maximumSize.width),
                             height: min(proposed.height, Self.maximumSize.height))
        let frame = Self.fit(bounded, screens: screens, fallback: fallback, minimum: Self.minimumSize)
        panel.setFrame(frame, display: false)
        model.recordDesktopPlayerWidth(frame.width)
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
