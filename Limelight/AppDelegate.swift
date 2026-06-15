//
//  AppDelegate.swift
//  Limelight
//
//  Bridges the SwiftUI app lifecycle to AppKit so we can own and manage the
//  overlay windows directly.
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    /// The single source of truth for the overlay. The menu reads/toggles this.
    let overlayController = OverlayController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The overlay starts hidden; the user reveals it via the menu toggle.
    }
}
