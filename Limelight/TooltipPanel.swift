//
//  TooltipPanel.swift
//  Limelight
//
//  A tiny, click-through panel that shows the toolbar's hover hints. AppKit's
//  built-in `.help()` tooltips render at a normal window level — below the
//  toolbar, which floats above the screen-saver level — so they'd be hidden
//  behind the bar (and don't show reliably for a non-activating background app).
//  We draw our own at a level just above the toolbar instead, positioned next to
//  whichever edge the bar is docked on.
//

import AppKit
import SwiftUI

@MainActor
final class TooltipPanel: NSPanel {

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 10, height: 10),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Show `text` next to `toolbarFrame`, sitting one level above the toolbar.
    func show(text: String,
              toolbarFrame: NSRect,
              orientation: ToolbarOrientation,
              edge: ToolbarEdge?,
              aboveLevel toolbarLevel: NSWindow.Level) {
        level = NSWindow.Level(rawValue: toolbarLevel.rawValue + 1)

        let root = TooltipBubble(text: text)
        if let host = contentViewController as? NSHostingController<TooltipBubble> {
            host.rootView = root
        } else {
            contentViewController = NSHostingController(rootView: root)
        }
        guard let view = contentViewController?.view else { return }
        view.layoutSubtreeIfNeeded()
        setContentSize(view.fittingSize)

        setFrameOrigin(origin(for: toolbarFrame, orientation: orientation, edge: edge))
        orderFrontRegardless()
    }

    func hide() {
        orderOut(nil)
    }

    /// Place the bubble beside the bar: below a horizontal bar (above it if it's
    /// docked at the bottom), or to the side of a vertical bar (away from its
    /// docked edge). Clamped onto the screen.
    private func origin(for bar: NSRect,
                        orientation: ToolbarOrientation,
                        edge: ToolbarEdge?) -> NSPoint {
        let size = frame.size
        let gap: CGFloat = 6
        var origin: NSPoint

        if orientation.isVertical {
            if edge == .right {
                origin = NSPoint(x: bar.minX - gap - size.width, y: bar.midY - size.height / 2)
            } else {
                origin = NSPoint(x: bar.maxX + gap, y: bar.midY - size.height / 2)
            }
        } else {
            let y = (edge == .bottom) ? bar.maxY + gap : bar.minY - gap - size.height
            origin = NSPoint(x: bar.midX - size.width / 2, y: y)
        }

        if let area = screen(for: bar)?.visibleFrame {
            origin.x = min(max(origin.x, area.minX), area.maxX - size.width)
            origin.y = min(max(origin.y, area.minY), area.maxY - size.height)
        }
        return origin
    }

    private func screen(for rect: NSRect) -> NSScreen? {
        let center = NSPoint(x: rect.midX, y: rect.midY)
        return NSScreen.screens.first(where: { NSMouseInRect(center, $0.frame, false) })
            ?? NSScreen.main
    }
}
