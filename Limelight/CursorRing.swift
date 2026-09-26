//
//  CursorRing.swift
//  Limelight
//
//  A circular highlight ring that follows the mouse cursor. A pure renderer: the
//  controller calls render(in:at:settings:) from the shared CursorTracker loop
//  each tick (reading the live Settings so changes apply immediately), and hide()
//  when the ring is turned off.
//
//  Per frame it only moves the layer; the path, glow, color, and opacity are
//  rebuilt only when a setting actually changes. Rebuilding the CGPath and
//  re-rasterizing the shadow every frame is what made the ring trail the cursor.
//

import AppKit
import QuartzCore

@MainActor
final class CursorRing {

    /// Blur radius of the soft outer glow, in points (not a user setting).
    static let glowRadius: CGFloat = 8

    private let ringLayer: CAShapeLayer = CursorRing.makeRingLayer()

    // Last-applied style, so we skip expensive work when only the position moved.
    private var appliedRadius: Double = .nan
    private var appliedStrokeWidth: Double = .nan
    private var appliedColor: RGBAColor?
    private var appliedOpacity: Double = .nan

    /// Position and style the ring on the window under the cursor, hopping it
    /// between screens as needed. Implicit animations are disabled for tight
    /// tracking; style is applied only on change.
    func render(in window: OverlayWindow, at point: CGPoint, settings: SettingsData) {
        guard let hostLayer = window.contentView?.layer else { return }

        if ringLayer.superlayer !== hostLayer {
            ringLayer.removeFromSuperlayer()
            ringLayer.contentsScale = window.backingScaleFactor
            hostLayer.addSublayer(ringLayer)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        // Geometry: rebuild the path + shadow only when the size changed.
        if settings.ringRadius != appliedRadius || settings.ringStrokeWidth != appliedStrokeWidth {
            let diameter = CGFloat(settings.ringRadius) * 2
            let bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
            let path = CGPath(ellipseIn: bounds, transform: nil)
            ringLayer.bounds = bounds
            ringLayer.path = path
            ringLayer.lineWidth = CGFloat(settings.ringStrokeWidth)
            // No explicit shadowPath: let the glow follow the stroked ring shape
            // (a filled shadow path would fill the center). It's only re-derived
            // here, on a style change — not every frame — so it's still cheap.
            appliedRadius = settings.ringRadius
            appliedStrokeWidth = settings.ringStrokeWidth
        }

        if settings.ringColor != appliedColor {
            let cg = settings.ringColor.cgColor
            ringLayer.strokeColor = cg
            ringLayer.shadowColor = cg
            appliedColor = settings.ringColor
        }

        if settings.ringOpacity != appliedOpacity {
            ringLayer.opacity = Float(settings.ringOpacity)
            appliedOpacity = settings.ringOpacity
        }

        // The only thing that changes most frames.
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
