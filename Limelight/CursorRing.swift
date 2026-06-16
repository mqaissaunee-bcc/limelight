//
//  CursorRing.swift
//  Limelight
//
//  A circular highlight ring that follows the mouse cursor. It's a pure
//  renderer: the controller calls render(in:at:) from the shared CursorTracker
//  loop each tick, and hide() when the ring is turned off.
//

import AppKit
import QuartzCore

@MainActor
final class CursorRing {

    // MARK: - Appearance (tweak these freely)

    /// Radius of the ring, in points (cursor-centered).
    static let radius: CGFloat = 30
    /// Stroke width of the ring outline, in points.
    static let strokeWidth: CGFloat = 4
    /// Default ring color (accent). Yellow/orange reads well over most content.
    static let defaultColor: NSColor = .systemYellow
    /// Overall opacity of the ring, 0...1.
    static let opacity: Float = 0.9
    /// Blur radius of the soft outer glow, in points.
    static let glowRadius: CGFloat = 8

    /// Live ring color; settable independently of the pen ink color.
    var color: NSColor = CursorRing.defaultColor {
        didSet { applyColor() }
    }

    private let ringLayer: CAShapeLayer = CursorRing.makeRingLayer()

    init() {
        applyColor()
    }

    private func applyColor() {
        ringLayer.strokeColor = color.cgColor
        ringLayer.shadowColor = color.cgColor
    }

    /// Position the ring on the window under the cursor, hopping it between
    /// screens as needed. Implicit animations are disabled for tight tracking.
    func render(in window: OverlayWindow, at point: CGPoint) {
        guard let hostLayer = window.contentView?.layer else { return }

        if ringLayer.superlayer !== hostLayer {
            ringLayer.removeFromSuperlayer()
            ringLayer.contentsScale = window.backingScaleFactor
            hostLayer.addSublayer(ringLayer)
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        ringLayer.position = point
        CATransaction.commit()
    }

    func hide() {
        ringLayer.removeFromSuperlayer()
    }

    private static func makeRingLayer() -> CAShapeLayer {
        let diameter = radius * 2
        let layer = CAShapeLayer()
        layer.bounds = CGRect(x: 0, y: 0, width: diameter, height: diameter)
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.path = CGPath(ellipseIn: layer.bounds, transform: nil)
        // Keep the live cursor ring above any annotation stroke layers.
        layer.zPosition = 1000

        layer.fillColor = nil
        layer.lineWidth = strokeWidth
        layer.opacity = opacity

        // Soft outer glow. The shadow is rendered outside the layer bounds;
        // masksToBounds stays false (the default) so it isn't clipped. Stroke
        // and shadow colors are applied per-instance in applyColor().
        layer.shadowRadius = glowRadius
        layer.shadowOpacity = 1
        layer.shadowOffset = .zero

        return layer
    }
}
