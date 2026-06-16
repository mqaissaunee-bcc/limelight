//
//  Spotlight.swift
//  Limelight
//
//  Darkens the screen the cursor is on, with a circular "hole" around the cursor
//  that stays at full brightness and follows it. A pure renderer driven by the
//  shared CursorTracker loop, reading radius and dim opacity live from settings.
//
//  The dim is a single CAShapeLayer whose path is the full window rect PLUS the
//  cursor circle, filled even-odd so the circle becomes a transparent cutout.
//

import AppKit
import QuartzCore

@MainActor
final class Spotlight {

    private let dimLayer: CAShapeLayer = Spotlight.makeDimLayer()

    func render(in window: OverlayWindow, at point: CGPoint, settings: SettingsData) {
        guard let hostLayer = window.contentView?.layer else { return }

        if dimLayer.superlayer !== hostLayer {
            dimLayer.removeFromSuperlayer()
            dimLayer.contentsScale = window.backingScaleFactor
            hostLayer.addSublayer(dimLayer)
        }

        let r = CGFloat(settings.spotlightRadius)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dimLayer.frame = hostLayer.bounds
        dimLayer.fillColor = NSColor.black.withAlphaComponent(CGFloat(settings.spotlightDimOpacity)).cgColor

        // Full-window rect + cursor circle, even-odd => the circle is a hole.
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
        // Behind annotation strokes (0) and the ring (1000) so they stay bright.
        layer.zPosition = -1
        return layer
    }
}
