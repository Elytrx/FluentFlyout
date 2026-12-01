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
    private let defaults: UserDefaults
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var desktopPlayer: DesktopPlayer?
    private var libraryWindow: NSPanel?
    private var displayWindow: NSWindow?
    private lazy var wallpaper = VisualizerWallpaper(model: model)
    private var sessionActive = true
    private var resumeWallpaperAudio = false
    private var banner: NSPanel?
    private var bannerDismissal: Task<Void, Never>?
    private var polling: Task<Void, Never>?

    init(demo: Bool) {
        self.demo = demo
        model = FlyoutModel(demo: demo)
        defaults = demo ? UserDefaults(suiteName: "io.github.elytrx.fluentflyout.demo")! : .standard
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(suspendSession),
            name: NSWorkspace.sessionDidResignActiveNotification, object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(resumeSession),
            name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil
        )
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
        model.toggleDesktopPlayer = { [weak self] in self?.toggleDesktopPlayer() }
        model.resetDesktopPlayer = { [weak self] in self?.desktopPlayer?.reset() }
        model.showSpotifyLibrary = { [weak self] in self?.showSpotifyLibrary() }
        model.showNowPlayingDisplay = { [weak self] in self?.showNowPlayingDisplay() }
        model.updateWallpaper = { [weak self] in self?.updateWallpaper() }
        if model.liveWallpaper { updateWallpaper() }

        if defaults.bool(forKey: "desktopPlayerVisible") {
            playerPanel().show()
        }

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
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        wallpaper.hide()
        model.visualizer.stop()
        polling?.cancel()
        bannerDismissal?.cancel()
    }

    @objc private func suspendSession() {
        guard sessionActive else { return }
        sessionActive = false
        resumeWallpaperAudio = model.liveWallpaper && model.wallpaperLayout.usesAudio &&
            (model.visualizer.state == .listening || model.visualizer.state == .starting)
        wallpaper.hide()
        model.visualizer.stop()
    }

    @objc private func resumeSession() {
        guard !sessionActive else { return }
        sessionActive = true
        if model.liveWallpaper {
            wallpaper.show()
            if resumeWallpaperAudio, model.wallpaperLayout.usesAudio { model.visualizer.start() }
        }
        resumeWallpaperAudio = false
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if sessionActive, model.liveWallpaper { wallpaper.show() }
    }

    private func updateWallpaper() {
        if sessionActive, model.liveWallpaper {
            wallpaper.show()
            if model.wallpaperLayout.usesAudio { model.visualizer.start() }
        } else {
            wallpaper.hide()
        }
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

    private func playerPanel() -> DesktopPlayer {
        if let desktopPlayer { return desktopPlayer }
        let player = DesktopPlayer(model: model, defaults: defaults)
        desktopPlayer = player
        return player
    }

    private func toggleDesktopPlayer() {
        popover.performClose(nil)
        dismissBanner()
        playerPanel().toggle()
    }

    private func showSpotifyLibrary() {
        popover.performClose(nil)
        if let libraryWindow {
            NSApp.activate(ignoringOtherApps: true)
            libraryWindow.makeKeyAndOrderFront(nil)
            return
        }
        let library = SpotifyLibrary(model: model, demo: demo)
        let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 465, height: 500),
                             styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "Spotify Library"
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentViewController = NSHostingController(rootView: SpotifyLibraryView(library: library, demo: demo))
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 420, height: 320)
        window.hidesOnDeactivate = false
        window.level = .floating
        window.center()
        library.window = window
        libraryWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func showNowPlayingDisplay() {
        popover.performClose(nil)
        if let displayWindow {
            NSApp.activate(ignoringOtherApps: true)
            displayWindow.makeKeyAndOrderFront(nil)
            if !displayWindow.styleMask.contains(.fullScreen) { displayWindow.toggleFullScreen(nil) }
            return
        }
        let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        let bounds = screen?.visibleFrame.insetBy(dx: 20, dy: 20) ?? NSRect(x: 0, y: 0, width: 820, height: 600)
        let window = NSWindow(contentRect: bounds, styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: false)
        window.title = "Now Playing Display"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .fullScreenPrimary
        let content = NSHostingController(rootView: NowPlayingDisplay(model: model) { [weak window] in window?.close() })
        content.sizingOptions = []
        window.contentViewController = content
        displayWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.toggleFullScreen(nil)
    }

    private func showTrackChange() {
        guard !popover.isShown, desktopPlayer?.isVisible != true, displayWindow?.isVisible != true,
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
