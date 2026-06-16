//
//  CursorRing.swift
//  Limelight
//
//  A circular highlight ring that follows the mouse cursor. A pure renderer: the
//  controller calls render(in:at:settings:) from the shared CursorTracker loop
//  each tick (reading the live Settings so changes apply immediately), and hide()
//  when the ring is turned off.
//

import AppKit
import QuartzCore

@MainActor
final class CursorRing {

    /// Blur radius of the soft outer glow, in points (not a user setting).
    static let glowRadius: CGFloat = 8

    private let ringLayer: CAShapeLayer = CursorRing.makeRingLayer()

    /// Position and style the ring on the window under the cursor, hopping it
    /// between screens as needed. Everything is read live from settings, with
    /// implicit animations disabled for tight tracking.
    func render(in window: OverlayWindow, at point: CGPoint, settings: SettingsData) {
        guard let hostLayer = window.contentView?.layer else { return }

        if ringLayer.superlayer !== hostLayer {
            ringLayer.removeFromSuperlayer()
            ringLayer.contentsScale = window.backingScaleFactor
            hostLayer.addSublayer(ringLayer)
        }

        let radius = CGFloat(settings.ringRadius)
        let diameter = radius * 2

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringLayer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        ringLayer.path = CGPath(ellipseIn: ringLayer.bounds, transform: nil)
        ringLayer.lineWidth = CGFloat(settings.ringStrokeWidth)
        ringLayer.strokeColor = settings.ringColor.cgColor
        ringLayer.shadowColor = settings.ringColor.cgColor
        ringLayer.opacity = Float(settings.ringOpacity)
        ringLayer.position = point
        CATransaction.commit()
    }

    func hide() {
        ringLayer.removeFromSuperlayer()
    }

    private static func makeRingLayer() -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.fillColor = nil
        layer.lineCap = .round
        // Keep the live cursor ring above any annotation stroke layers.
        layer.zPosition = 1000
        // Soft outer glow; color is applied per-frame from settings.
        layer.shadowRadius = glowRadius
        layer.shadowOpacity = 1
        layer.shadowOffset = .zero
        return layer
    }
}
