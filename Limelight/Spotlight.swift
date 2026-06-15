//
//  Spotlight.swift
//  Limelight
//
//  Darkens the screen the cursor is on, with a circular "hole" around the cursor
//  that stays at full brightness and follows it. A pure renderer driven by the
//  shared CursorTracker loop: render(in:at:) each tick, hide() when turned off.
//
//  The dim is a single CAShapeLayer whose path is the full window rect PLUS the
//  cursor circle, filled even-odd so the circle becomes a transparent cutout.
//

import AppKit
import QuartzCore

@MainActor
final class Spotlight {

    // MARK: - Appearance (tweak these freely)

    /// Radius of the bright spotlight hole, in points.
    static let radius: CGFloat = 100
    /// Opacity of the surrounding black dim, 0...1.
    static let dimOpacity: CGFloat = 0.65

    private let dimLayer: CAShapeLayer = Spotlight.makeDimLayer()

    /// Dim the window under the cursor and cut the hole at the cursor point,
    /// hopping the dim to whichever screen the cursor is on.
    func render(in window: OverlayWindow, at point: CGPoint) {
        guard let hostLayer = window.contentView?.layer else { return }

        if dimLayer.superlayer !== hostLayer {
            dimLayer.removeFromSuperlayer()
            dimLayer.contentsScale = window.backingScaleFactor
            hostLayer.addSublayer(dimLayer)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dimLayer.frame = hostLayer.bounds

        // Full-window rect + cursor circle, even-odd => the circle is a hole.
        let r = Self.radius
        let cutout = CGRect(x: point.x - r, y: point.y - r, width: r * 2, height: r * 2)
        let path = CGMutablePath()
        path.addRect(dimLayer.bounds)
        path.addEllipse(in: cutout)
        dimLayer.path = path
        CATransaction.commit()
    }

    func hide() {
        dimLayer.removeFromSuperlayer()
    }

    private static func makeDimLayer() -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.fillRule = .evenOdd
        layer.fillColor = NSColor.black.withAlphaComponent(dimOpacity).cgColor
        // Behind annotation strokes (0) and the ring (1000) so they stay bright.
        layer.zPosition = -1
        return layer
    }
}
