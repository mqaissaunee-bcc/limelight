//
//  CursorTracker.swift
//  Limelight
//
//  The single cursor-tracking loop, driven by a CVDisplayLink synced to the
//  display refresh. Each tick it works out which screen's overlay window holds
//  the cursor and reports that window plus the cursor point in the window's view
//  space. Both the cursor ring and the spotlight render from this one loop — no
//  feature starts its own timer.
//

import AppKit
import QuartzCore
import CoreVideo

@MainActor
final class CursorTracker: NSObject {

    /// Supplies the current overlay windows (one per screen). Read every tick so
    /// window rebuilds (display reconfiguration) are picked up automatically.
    var overlayWindows: () -> [OverlayWindow] = { [] }

    /// Called each tick with the window under the cursor and the cursor point in
    /// that window's (non-flipped, y-up) view space.
    var onTick: ((OverlayWindow, CGPoint) -> Void)?

    private var displayLink: CVDisplayLink?

    func start() {
        guard displayLink == nil else { return }

        var link: CVDisplayLink?
        CVDisplayLinkCreateWithActiveCGDisplays(&link)
        guard let link else { return }

        // The C callback can't capture context, so pass `self` through the
        // user-info pointer and hop back to the main thread to touch AppKit.
        let context = Unmanaged.passUnretained(self).toOpaque()
        CVDisplayLinkSetOutputCallback(link, { _, _, _, _, _, ctx -> CVReturn in
            guard let ctx else { return kCVReturnSuccess }
            let tracker = Unmanaged<CursorTracker>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async {
                _ = tracker.perform(#selector(CursorTracker.tick))
            }
            return kCVReturnSuccess
        }, context)

        displayLink = link
        CVDisplayLinkStart(link)
    }

    func stop() {
        if let displayLink {
            CVDisplayLinkStop(displayLink)
        }
        displayLink = nil
    }

    @objc func tick() {
        let location = NSEvent.mouseLocation
        let windows = overlayWindows()

        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(location, $0.frame, false) }),
              let window = windows.first(where: { $0.displayID == screen.displayID }) else { return }

        // Global (screen) coordinates -> window/view coordinates.
        let viewPoint = CGPoint(x: location.x - window.frame.origin.x,
                                y: location.y - window.frame.origin.y)
        onTick?(window, viewPoint)
    }

    deinit {
        if let displayLink {
            CVDisplayLinkStop(displayLink)
        }
    }
}
