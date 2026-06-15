//
//  CursorRing.swift
//  Limelight
//
//  A circular highlight ring that follows the mouse cursor. Tracking is driven
//  by a CVDisplayLink synced to the display refresh; each tick repositions the
//  ring layer onto whichever screen's overlay window currently holds the cursor.
//

import AppKit
import QuartzCore
import CoreVideo

@MainActor
final class CursorRing: NSObject {

    // MARK: - Appearance (tweak these freely)

    /// Radius of the ring, in points (cursor-centered).
    static let radius: CGFloat = 30
    /// Stroke width of the ring outline, in points.
    static let strokeWidth: CGFloat = 4
    /// Ring color (accent). Yellow/orange reads well over most content.
    static let color: NSColor = .systemYellow
    /// Overall opacity of the ring, 0...1.
    static let opacity: Float = 0.9
    /// Blur radius of the soft outer glow, in points.
    static let glowRadius: CGFloat = 8

    // MARK: - Wiring

    /// Supplies the current overlay windows (one per screen). Read every tick so
    /// window rebuilds (display reconfiguration) are picked up automatically.
    var overlayWindows: () -> [OverlayWindow] = { [] }

    // MARK: - State

    private let ringLayer: CAShapeLayer = CursorRing.makeRingLayer()
    private var displayLink: CVDisplayLink?

    // MARK: - Lifecycle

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
            let ring = Unmanaged<CursorRing>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async {
                // `perform` is nonisolated, so this is a legal hop onto the main
                // thread where `tick()` actually runs (back-deployable to 13).
                _ = ring.perform(#selector(CursorRing.tick))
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
        ringLayer.removeFromSuperlayer()
    }

    // MARK: - Per-frame tracking

    @objc func tick() {
        let location = NSEvent.mouseLocation
        let windows = overlayWindows()

        // Which screen holds the cursor, and is its overlay window available?
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(location, $0.frame, false) }),
              let window = windows.first(where: { $0.displayID == screen.displayID }),
              let hostLayer = window.contentView?.layer else { return }

        // Hop the ring to the screen that currently holds the cursor.
        if ringLayer.superlayer !== hostLayer {
            ringLayer.removeFromSuperlayer()
            ringLayer.contentsScale = window.backingScaleFactor
            hostLayer.addSublayer(ringLayer)
        }

        // Global (screen) coordinates -> window/view coordinates. The content
        // view fills the window and is non-flipped (y-up), so we just subtract
        // the window's origin in screen space.
        let viewPoint = CGPoint(x: location.x - window.frame.origin.x,
                                y: location.y - window.frame.origin.y)

        // Tight tracking: suppress the implicit position animation so the ring
        // snaps to the cursor with no lag or trailing.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringLayer.position = viewPoint
        CATransaction.commit()
    }

    // MARK: - Ring construction

    private static func makeRingLayer() -> CAShapeLayer {
        let diameter = radius * 2
        let layer = CAShapeLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.path = CGPath(ellipseIn: layer.bounds, transform: nil)
        // Keep the live cursor ring above any annotation stroke layers.
        layer.zPosition = 1000

        layer.fillColor = nil
        layer.strokeColor = color.cgColor
        layer.lineWidth = strokeWidth
        layer.opacity = opacity

        // Soft outer glow. The shadow is rendered outside the layer bounds;
        // masksToBounds stays false (the default) so it isn't clipped.
        layer.shadowColor = color.cgColor
        layer.shadowRadius = glowRadius
        layer.shadowOpacity = 1
        layer.shadowOffset = .zero

        return layer
    }

    deinit {
        if let displayLink {
            CVDisplayLinkStop(displayLink)
        }
    }
}
