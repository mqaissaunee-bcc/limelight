//
//  AppDelegate.swift
//  Limelight
//
//  Bridges the SwiftUI app lifecycle to AppKit so we can own and manage the
//  overlay windows, global hotkeys, settings, and Preferences window directly.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    /// The single source of truth for all tunables (loaded from UserDefaults).
    let settings: Settings
    /// The single source of truth for overlay state. The menu reads/toggles this.
    let overlayController: OverlayController
    /// Owns the Preferences window.
    let preferences: PreferencesController

    private let hotKeyManager = HotKeyManager()

    override init() {
        let settings = Settings()
        self.settings = settings
        self.overlayController = OverlayController(settings: settings)
        self.preferences = PreferencesController(settings: settings)
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Global hotkeys are the primary control surface: they fire even while
        // the overlay is capturing the mouse, so there's always a way out.
        hotKeyManager.register(
            toggleAnnotation: { [overlayController] in overlayController.toggleAnnotation() },
            toggleRing:       { [overlayController] in overlayController.toggleRing() },
            toggleSpotlight:  { [overlayController] in overlayController.toggleSpotlight() },
            toggleLaser:      { [overlayController] in overlayController.toggleLaser() },
            toggleAutoFade:   { [overlayController] in overlayController.toggleAutoFade() },
            cycleTool:        { [overlayController] in overlayController.cycleTool() },
            undo:             { [overlayController] in overlayController.undo() },
            clear:            { [overlayController] in overlayController.clear() },
            toggleToolbar:    { [overlayController] in overlayController.toggleToolbar() }
        )

        // Reopen the toolbar where/how it was last left, if it was showing.
        overlayController.restoreToolbar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager.unregister()
    }
}
