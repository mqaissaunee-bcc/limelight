//
//  ToolbarPanel.swift
//  Limelight
//
//  A small floating control bar. It's a non-activating NSPanel so clicking its
//  buttons never steals focus from the slides underneath, and it sits ABOVE the
//  annotation overlay so the capturing overlay can't intercept its buttons.
//

import AppKit
import SwiftUI

final class ToolbarPanel: NSPanel {

    /// Frame origin captured at the start of a drag gesture.
    private var dragAnchor: NSPoint?

    init(controller: OverlayController, settings: Settings) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 44),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false

        // One level above the overlay (.screenSaver) so buttons stay clickable
        // even while the overlay is capturing the mouse.
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = false

        let root = ToolbarView(controller: controller, settings: settings) { [weak self] translation, ended in
            self?.handleDrag(translation: translation, ended: ended)
        }
        let host = NSHostingController(rootView: root)
        contentViewController = host

        // Size to the SwiftUI content, then park at top center of the main screen.
        host.view.layoutSubtreeIfNeeded()
        setContentSize(host.view.fittingSize)
        positionAtTopCenter()
    }

    // Non-activating: never become key/main so focus stays with the slides.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    private func handleDrag(translation: CGSize, ended: Bool) {
        if dragAnchor == nil { dragAnchor = frame.origin }
        guard let anchor = dragAnchor else { return }
        // SwiftUI's y grows downward; screen y grows upward.
        setFrameOrigin(NSPoint(x: anchor.x + translation.width,
                               y: anchor.y - translation.height))
        if ended { dragAnchor = nil }
    }

    private func positionAtTopCenter() {
        guard let screen = NSScreen.main else { return }
        let area = screen.visibleFrame
        let size = frame.size
        setFrameOrigin(NSPoint(x: area.midX - size.width / 2,
                               y: area.maxY - size.height - 12))
    }
}
