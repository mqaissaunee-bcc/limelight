//
//  ZoomPanel.swift
//  Limelight
//
//  Zoom Region: the window that shows the enlarged picture, and the thin
//  outline drawn around the part of the screen being enlarged. Both are
//  non-activating, click-through panels: they never take the keyboard or the
//  mouse, so scrolling and typing go straight to the app underneath.
//

import AppKit
import IOSurface
import QuartzCore

final class ZoomPanel: NSPanel {

    private let imageLayer = CALayer()

    init(plan: ZoomPlan, edge: NSColor) {
        super.init(
            contentRect: plan.window,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true

        // One level above the overlay (.screenSaver). Full screen, that keeps
        // the cursor ring from showing twice: once at the real pointer and
        // once, enlarged, in the picture.
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        // The panel's edge is the accent color; around a full-screen picture
        // the display is black.
        let backdrop: NSColor = plan.fullScreen ? .black : edge
        isOpaque = true
        backgroundColor = backdrop
        hasShadow = !plan.fullScreen

        let content = NSView(frame: NSRect(origin: .zero, size: plan.window.size))
        content.wantsLayer = true
        content.layer?.backgroundColor = backdrop.cgColor

        imageLayer.frame = plan.view
        imageLayer.backgroundColor = NSColor.black.cgColor
        imageLayer.contentsGravity = .resize
        // New frames replace the old one at once, with no cross-fade.
        imageLayer.actions = ["contents": NSNull()]
        content.layer?.addSublayer(imageLayer)

        contentView = content
        setFrame(plan.window, display: true)
    }

    /// Show the newest frame.
    func show(_ surface: IOSurface) {
        imageLayer.contents = surface
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// A thin outline just outside the part of the screen being zoomed, so the
/// presenter can see where to keep the pointer. Drawn outside the rectangle, so
/// it does not appear in the enlarged picture.
final class ZoomOutlineWindow: NSPanel {

    /// How far the window extends beyond the zoomed rectangle on each side.
    private static let reach: CGFloat = 5

    init(around source: CGRect, color: NSColor) {
        let frame = source.insetBy(dx: -Self.reach, dy: -Self.reach)
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false

        let content = NSView(frame: NSRect(origin: .zero, size: frame.size))
        content.wantsLayer = true

        // The line runs 2–4 pt outside the zoomed rectangle, over a darker line
        // so it shows on light and dark backgrounds alike.
        let path = CGPath(rect: content.bounds.insetBy(dx: 2, dy: 2), transform: nil)
        let shadow = CAShapeLayer()
        shadow.path = path
        shadow.fillColor = nil
        shadow.strokeColor = NSColor.black.withAlphaComponent(0.6).cgColor
        shadow.lineWidth = 4
        let line = CAShapeLayer()
        line.path = path
        line.fillColor = nil
        line.strokeColor = color.cgColor
        line.lineWidth = 2
        content.layer?.addSublayer(shadow)
        content.layer?.addSublayer(line)

        contentView = content
        setFrame(frame, display: true)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
