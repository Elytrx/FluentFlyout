import AppKit
import SwiftUI

@main
struct FluentFlyoutApp {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = FlyoutDelegate(demo: CommandLine.arguments.contains("--demo"))
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
private final class FlyoutDelegate: NSObject, NSApplicationDelegate {
    private let model: FlyoutModel
    private let demo: Bool
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var banner: NSPanel?
    private var bannerDismissal: Task<Void, Never>?
    private var polling: Task<Void, Never>?

    init(demo: Bool) {
        self.demo = demo
        model = FlyoutModel(demo: demo)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentViewController = NSHostingController(rootView: FlyoutView(model: model))
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem?.button {
            button.target = self
            button.action = #selector(togglePopover)
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "FluentFlyout")
            button.imagePosition = .imageLeading
            button.setAccessibilityLabel("FluentFlyout")
        }
        model.updateMenuBar = { [weak self] in self?.updateMenuBar() }
        model.showTrackChange = { [weak self] in self?.showTrackChange() }

        polling = Task { [weak self] in
            await self?.model.refresh()
            if self?.demo == true { self?.togglePopover() }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                await self.model.refresh()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        polling?.cancel()
        bannerDismissal?.cancel()
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button else { return }
        dismissBanner()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        Task { await model.refresh() }
    }

    private func updateMenuBar() {
        guard let button = statusItem?.button else { return }
        let track = model.track
        button.title = model.showMenuBarTitle ? track.map { String($0.title.prefix(26)) } ?? "" : ""
        button.toolTip = track.map { "\($0.title) · \($0.key.player.name)" } ?? "FluentFlyout"
    }

    private func showTrackChange() {
        guard !popover.isShown,
              let track = model.track,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        else { return }
        dismissBanner()

        let contentRect = NSRect(x: 0, y: 0, width: 300, height: 74)
        let panel = NSPanel(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false

        let background = NSVisualEffectView(frame: contentRect)
        background.material = .hudWindow
        background.blendingMode = .behindWindow
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 14
        background.layer?.masksToBounds = true

        let view = NSHostingView(rootView: TrackChangeView(model: model, track: track))
        view.frame = background.bounds
        view.autoresizingMask = [.width, .height]
        background.addSubview(view)
        panel.contentView = background
        panel.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - contentRect.width - 16,
                                          y: screen.visibleFrame.maxY - 14))
        panel.orderFrontRegardless()
        banner = panel
        bannerDismissal = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { self?.dismissBanner() }
        }
    }

    private func dismissBanner() {
        bannerDismissal?.cancel()
        bannerDismissal = nil
        banner?.orderOut(nil)
        banner = nil
    }
}
