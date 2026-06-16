//
//  AppDelegate.swift
//  Limelight
//
//  Bridges the SwiftUI app lifecycle to AppKit so we can own and manage the
//  overlay windows and global hotkeys directly.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    /// The single source of truth for the overlay. The menu reads/toggles this.
    let overlayController = OverlayController()

    private let hotKeyManager = HotKeyManager()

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
            clear:            { [overlayController] in overlayController.clear() }
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        hotKeyManager.unregister()
    }
}
