import AppKit
import SwiftUI

@main
struct FlowApp {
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
private final class FlyoutDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let model: FlyoutModel
    private let demo: Bool
    private let defaults: UserDefaults
    private let popover = NSPopover()
    private var statusItem: NSStatusItem?
    private var desktopPlayer: DesktopPlayer?
    private var libraryWindow: NSPanel?
    private var displayWindow: NSWindow?
    private var settingsWindow: NSPanel?
    private lazy var wallpaper = VisualizerWallpaper(model: model)
    private var sessionActive = true
    private var resumeAudio = false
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
            button.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "Flow")
            button.imagePosition = .imageLeading
            button.setAccessibilityLabel("Flow")
        }
        model.updateMenuBar = { [weak self] in self?.updateMenuBar() }
        model.showTrackChange = { [weak self] in self?.showTrackChange() }
        model.updateDesktopPlayer = { [weak self] in self?.updateDesktopPlayer() }
        model.resetDesktopPlayer = { [weak self] in self?.playerPanel().reset() }
        model.resizeDesktopPlayer = { [weak self] width in self?.playerPanel().resize(width: width) }
        model.showSpotifyLibrary = { [weak self] in self?.showSpotifyLibrary() }
        model.showNowPlayingDisplay = { [weak self] in self?.showNowPlayingDisplay() }
        model.showSettings = { [weak self] in self?.showSettings() }
        model.updateWallpaper = { [weak self] in self?.updateWallpaper() }
        model.updateArtworkEffects = { [weak self] in self?.startAudioForVisibleLayouts() }
        if model.liveWallpaper { updateWallpaper() }

        updateDesktopPlayer()
        configureApplicationMenu()
        if model.openNowPlayingOnLaunch {
            showNowPlayingDisplay()
        } else if demo {
            togglePopover()
        }

        polling = Task { [weak self] in
            await self?.model.refresh()
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                guard !Task.isCancelled, let self else { return }
                await self.model.refresh()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if model.openNowPlayingOnLaunch {
            showNowPlayingDisplay()
        } else if !popover.isShown {
            togglePopover()
        }
        return false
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
        resumeAudio = model.visualizer.state == .listening || model.visualizer.state == .starting
        wallpaper.hide()
        model.visualizer.stop()
    }

    @objc private func resumeSession() {
        guard !sessionActive else { return }
        sessionActive = true
        if model.liveWallpaper {
            wallpaper.show()
        }
        if resumeAudio { model.visualizer.start() }
        resumeAudio = false
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        if sessionActive, model.liveWallpaper { wallpaper.show() }
    }

    private func updateWallpaper() {
        if sessionActive, model.liveWallpaper {
            wallpaper.show()
            if model.wallpaperNeedsAudio { model.visualizer.start() }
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
        button.toolTip = track.map { "\($0.title) · \($0.key.player.name)" } ?? "Flow"
    }

    private func playerPanel() -> DesktopPlayer {
        if let desktopPlayer { return desktopPlayer }
        let player = DesktopPlayer(model: model, defaults: defaults)
        desktopPlayer = player
        return player
    }

    private func updateDesktopPlayer() {
        if model.desktopPlayerVisible {
            dismissBanner()
            playerPanel().show()
            if sessionActive, model.desktopNeedsAudio { model.visualizer.start() }
        } else {
            desktopPlayer?.hide()
        }
    }

    private func startAudioForVisibleLayouts() {
        guard sessionActive else { return }
        if (model.liveWallpaper && model.wallpaperNeedsAudio) ||
            (model.desktopPlayerVisible && model.desktopNeedsAudio) ||
            (displayWindow?.isVisible == true && model.displayNeedsAudio) {
            model.visualizer.start()
        }
    }

    private func showSettings() {
        popover.performClose(nil)
        let panel: NSPanel
        if let settingsWindow {
            panel = settingsWindow
        } else {
            panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 720, height: 610),
                            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            panel.title = "Flow Settings"
            panel.appearance = NSAppearance(named: .darkAqua)
            panel.isReleasedWhenClosed = false
            panel.hidesOnDeactivate = false
            panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            panel.level = .floating
            let content = NSHostingController(rootView: FlyoutSettingsPanel(model: model, windowActions: true) {
                [weak panel] in panel?.close()
            })
            content.sizingOptions = []
            panel.contentViewController = content
            panel.contentMinSize = NSSize(width: 510, height: 365)
            panel.center()
            settingsWindow = panel
        }
        // Let the transient menu-bar widget close before activating its separate settings window.
        DispatchQueue.main.async {
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        }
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
        dismissBanner()
        NSApp.setActivationPolicy(.regular)
        if let displayWindow {
            NSApp.activate(ignoringOtherApps: true)
            displayWindow.makeKeyAndOrderFront(nil)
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
        window.contentMinSize = NSSize(width: 580, height: 420)
        window.delegate = self
        let content = NSHostingController(rootView: NowPlayingDisplay(model: model) { [weak window] in window?.close() })
        content.sizingOptions = []
        window.contentViewController = content
        displayWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.toggleFullScreen(nil)
        if sessionActive, model.displayNeedsAudio { model.visualizer.start() }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === displayWindow else { return }
        displayWindow = nil
        DispatchQueue.main.async { [weak self] in
            if self?.displayWindow == nil { NSApp.setActivationPolicy(.accessory) }
        }
    }

    private func configureApplicationMenu() {
        let mainMenu = NSMenu()
        let applicationItem = NSMenuItem()
        mainMenu.addItem(applicationItem)
        let applicationMenu = NSMenu(title: "Flow")
        applicationMenu.addItem(withTitle: "Quit Flow", action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q")
        applicationItem.submenu = applicationMenu
        NSApp.mainMenu = mainMenu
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
