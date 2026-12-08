//
//  ZoomSelectionWindow.swift
//  Limelight
//
//  Zoom Region: the window that takes the drag when choosing what to zoom. One
//  per display. It dims the screen slightly, shows a crosshair, and draws the
//  rectangle as it is dragged. It is a non-activating panel, so the app
//  underneath keeps the keyboard focus the whole time.
//

import AppKit

final class ZoomSelectionWindow: NSPanel {

    /// The display this window covers.
    let displayID: CGDirectDisplayID

    /// - Parameter onFinish: called once with the chosen rectangle in global
    ///   screen coordinates, or nil if the drag was too small to mean anything.
    init(screen: NSScreen, accent: NSColor, onFinish: @escaping (CGRect?) -> Void) {
        displayID = screen.displayID

        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true

        // Above the overlay, so the drag lands here and not on the ink canvas.
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false

        let view = ZoomSelectionView(frame: NSRect(origin: .zero, size: screen.frame.size))
        view.accent = accent
        let origin = screen.frame.origin
        view.onFinish = { rect in
            onFinish(rect.map { $0.offsetBy(dx: origin.x, dy: origin.y) })
        }
        contentView = view
        setFrame(screen.frame, display: true)
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class ZoomSelectionView: NSView {

    var accent: NSColor = .systemYellow
    /// Called with the chosen rectangle in this view's coordinates, or nil.
    var onFinish: ((CGRect?) -> Void)?

    private var dragStart: CGPoint?
    private var selection: CGRect?
    private var trackingArea: NSTrackingArea?

    // The app is not active while choosing, so take the very first click.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - Crosshair

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: .zero,
                                  options: [.activeAlways, .inVisibleRect, .mouseMoved, .cursorUpdate],
                                  owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func cursorUpdate(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    override func mouseMoved(with event: NSEvent) {
        NSCursor.crosshair.set()
    }

    // MARK: - Drag

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        dragStart = point
        selection = CGRect(origin: point, size: .zero)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        let point = convert(event.locationInWindow, from: nil)
        selection = CGRect(x: min(dragStart.x, point.x), y: min(dragStart.y, point.y),
                           width: abs(point.x - dragStart.x), height: abs(point.y - dragStart.y))
            .intersection(bounds)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard dragStart != nil else { return }
        let chosen = selection
        dragStart = nil
        selection = nil
        needsDisplay = true
        if let chosen, !chosen.isNull,
           chosen.width >= ZoomLayout.minSelection, chosen.height >= ZoomLayout.minSelection {
            onFinish?(chosen.integral)
        } else {
            onFinish?(nil)          // a stray click, not a selection
        }
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        let dim = NSColor.black.withAlphaComponent(0.28)

        guard let selection, selection.width >= 1, selection.height >= 1 else {
            dim.setFill()
            bounds.fill()
            drawHint()
            return
        }

        // Dim everything except the rectangle. The rectangle keeps a film too
        // faint to see, so it is still part of the window for the mouse.
        let outside = NSBezierPath(rect: bounds)
        outside.append(NSBezierPath(rect: selection))
        outside.windingRule = .evenOdd
        dim.setFill()
        outside.fill()
        NSColor.white.withAlphaComponent(0.02).setFill()
        selection.fill()

        let shadow = NSBezierPath(rect: selection)
        shadow.lineWidth = 4
        NSColor.black.withAlphaComponent(0.6).setStroke()
        shadow.stroke()
        let edge = NSBezierPath(rect: selection)
        edge.lineWidth = 2
        accent.setStroke()
        edge.stroke()
    }

    /// A short prompt near the top of the display, shown until the drag starts.
    private func drawHint() {
        let text = "Drag to choose what to zoom   ·   Esc to cancel" as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
            .foregroundColor: NSColor.white,
        ]
        let size = text.size(withAttributes: attributes)
        let pad = CGSize(width: 16, height: 9)
        let box = CGRect(x: (bounds.midX - size.width / 2 - pad.width).rounded(),
                         y: (bounds.maxY - 90 - size.height - 2 * pad.height).rounded(),
                         width: size.width + 2 * pad.width, height: size.height + 2 * pad.height)
        NSColor.black.withAlphaComponent(0.7).setFill()
        NSBezierPath(roundedRect: box, xRadius: 10, yRadius: 10).fill()
        text.draw(at: CGPoint(x: box.minX + pad.width, y: box.minY + pad.height), withAttributes: attributes)
    }
}
