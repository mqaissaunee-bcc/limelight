//
//  PreferencesController.swift
//  Limelight
//
//  Owns the Preferences window. Because this is an LSUIElement agent app with no
//  Dock icon, opening the window must activate the app and make the window key,
//  or it won't receive focus or keyboard input.
//

import AppKit
import SwiftUI

@MainActor
final class PreferencesController: NSObject {

    private let settings: Settings
    private var window: NSWindow?

    /// Called by the Shortcuts tab as recording starts/stops so the app can
    /// release its global hotkeys and let the combo reach the recorder.
    var onHotKeyRecording: (Bool) -> Void = { _ in }

    init(settings: Settings) {
        self.settings = settings
        super.init()
    }

    func show() {
        if window == nil {
            let root = PreferencesView(settings: settings,
                                       onHotKeyRecording: { [weak self] in self?.onHotKeyRecording($0) })
            let hosting = NSHostingController(rootView: root)
            let created = NSWindow(contentViewController: hosting)
            created.title = "Limelight Preferences"
            created.styleMask = [.titled, .closable]
            created.isReleasedWhenClosed = false
            created.center()
            window = created
        }

        // Agent app: activate so the window can actually take focus / keys.
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        window?.makeKeyAndOrderFront(nil)
    }
}
