//
//  AppDelegate.swift
//  Limelight
//
//  Bridges the SwiftUI app lifecycle to AppKit so we can own and manage the
//  overlay windows, global hotkeys, settings, and Preferences window directly.
//

import AppKit
import Combine

final class AppDelegate: NSObject, NSApplicationDelegate {

    /// The single source of truth for all tunables (loaded from UserDefaults).
    let settings: Settings
    /// The single source of truth for overlay state. The menu reads/toggles this.
    let overlayController: OverlayController
    /// Owns the Preferences window.
    let preferences: PreferencesController

    private let hotKeyManager = HotKeyManager()
    private var cancellables: Set<AnyCancellable> = []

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
        let handlers: [HotKeyAction: @MainActor () -> Void] = [
            .toggleAnnotation: { [overlayController] in overlayController.toggleAnnotation() },
            .toggleRing:       { [overlayController] in overlayController.toggleRing() },
            .toggleSpotlight:  { [overlayController] in overlayController.toggleSpotlight() },
            .toggleLaser:      { [overlayController] in overlayController.toggleLaser() },
            .toggleWhiteboard: { [overlayController] in overlayController.toggleWhiteboard() },
            .toggleAutoFade:   { [overlayController] in overlayController.toggleAutoFade() },
            .cycleTool:        { [overlayController] in overlayController.cycleTool() },
            .undo:             { [overlayController] in overlayController.undo() },
            .clear:            { [overlayController] in overlayController.clear() },
            .toggleToolbar:    { [overlayController] in overlayController.toggleToolbar() },
            .toggleZoom:       { [overlayController] in overlayController.toggleZoom() }
        ]
        hotKeyManager.configure(handlers: handlers,
                                bindings: HotKeyAction.resolve(settings.data.shortcuts))

        // Re-register whenever the user edits a shortcut in Preferences.
        settings.$data
            .map(\.shortcuts)
            .removeDuplicates()
            .sink { [hotKeyManager] stored in
                hotKeyManager.update(bindings: HotKeyAction.resolve(stored))
            }
            .store(in: &cancellables)

        // Let Preferences release the hotkeys while recording a new one.
        preferences.onHotKeyRecording = { [hotKeyManager] recording in
            recording ? hotKeyManager.suspend() : hotKeyManager.resume()
        }

        // While a zoom is up (or its rectangle is being chosen), Escape closes
        // it. The zoom never takes keyboard focus, so this is a global hotkey
        // that exists only for that time.
        overlayController.onZoomActiveChanged = { [hotKeyManager, overlayController] active in
            if active {
                hotKeyManager.setEscape { overlayController.endZoom() }
            } else {
                hotKeyManager.setEscape(nil)
            }
        }

        // Reopen the toolbar where/how it was last left, if it was showing.
        overlayController.restoreToolbar()
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager.unregister()
    }
}
