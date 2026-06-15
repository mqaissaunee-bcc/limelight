//
//  OverlayWindow.swift
//  Limelight
//
//  A borderless, click-through window that floats above everything — including
//  fullscreen apps and all Spaces. This is the canvas the cursor ring and
//  annotations draw into.
//

import AppKit

final class OverlayWindow: NSWindow {

    /// The display this window covers; used to route the cursor ring to the
    /// window on whichever monitor the cursor is currently on.
    let displayID: CGDirectDisplayID

    init(screen: NSScreen) {
        displayID = screen.displayID

        super.init(
            contentRect: screen.frame,
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )

        // Transparent, shadowless, click-through.
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        ignoresMouseEvents = true

        // Float above normal windows AND fullscreen apps.
        level = .screenSaver

        // Persist across Spaces and ride over fullscreen apps without
        // triggering a Space switch.
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        // Don't steal focus or show in the window cycle.
        isReleasedWhenClosed = false

        contentView = OverlayContentView(frame: NSRect(origin: .zero, size: screen.frame.size))

        // Borderless windows take their frame from contentRect, but set it
        // explicitly so the window lands on the correct screen.
        setFrame(screen.frame, display: true)
    }

    // Borderless windows can't become key/main by default; keep it that way so
    // we never grab keyboard focus from the app underneath.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Layer-backed canvas filling the overlay window. The cursor ring is added as
/// a sublayer of this view's backing layer.
final class OverlayContentView: NSView {

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
}

extension NSScreen {
    /// The CoreGraphics display ID backing this screen.
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
