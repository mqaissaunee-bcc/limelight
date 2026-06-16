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

    /// The drawing canvas backing this window.
    var annotationView: AnnotationView? { contentView as? AnnotationView }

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

        contentView = AnnotationView(frame: NSRect(origin: .zero, size: screen.frame.size))

        // Borderless windows take their frame from contentRect, but set it
        // explicitly so the window lands on the correct screen.
        setFrame(screen.frame, display: true)
    }

    /// Allow this borderless window to become key only while annotating, so the
    /// Escape key can reach the annotation view. Otherwise we never grab focus
    /// from the app underneath.
    var keyable = false

    override var canBecomeKey: Bool { keyable }
    override var canBecomeMain: Bool { false }
}

extension NSScreen {
    /// The CoreGraphics display ID backing this screen.
    var displayID: CGDirectDisplayID {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}
