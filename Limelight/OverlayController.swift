//
//  OverlayController.swift
//  Limelight
//
//  Owns one overlay window per screen and manages their lifecycle: showing,
//  hiding, and rebuilding when the display configuration changes.
//

import AppKit
import Combine

@MainActor
final class OverlayController: ObservableObject {

    /// Whether the overlay is currently shown. Drives the menu toggle's label.
    @Published private(set) var isVisible = false

    private var windows: [OverlayWindow] = []
    private let cursorRing = CursorRing()

    init() {
        // The ring reads the live window list each tick, so it follows rebuilds.
        cursorRing.overlayWindows = { [weak self] in self?.windows ?? [] }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Public API

    func toggle() {
        isVisible ? hide() : show()
    }

    func show() {
        rebuildWindows()
        windows.forEach { $0.orderFrontRegardless() }
        cursorRing.start()
        isVisible = true
    }

    func hide() {
        cursorRing.stop()
        windows.forEach { $0.orderOut(nil) }
        isVisible = false
    }

    // MARK: - Window management

    /// Tear down existing overlays and create a fresh one per screen.
    private func rebuildWindows() {
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { OverlayWindow(screen: $0) }
    }

    /// Rebuild overlays when displays are added/removed or rearranged.
    @objc private func screenParametersChanged() {
        guard isVisible else { return }
        rebuildWindows()
        windows.forEach { $0.orderFrontRegardless() }
    }
}
