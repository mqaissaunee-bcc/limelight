//
//  Laser.swift
//  Limelight
//
//  A laser-pointer: a bright glowing dot with a short fading trail that follows
//  the cursor, for transient pointing without permanent ink. A pure renderer
//  driven by the shared CursorTracker loop, reading dot size, color, and trail
//  duration live from settings. Distinct from the persistent CursorRing.
//

import AppKit
import QuartzCore

@MainActor
final class Laser {

    /// Blur radius of the head dot's soft outer glow, in points (not a setting).
    static let glowRadius: CGFloat = 8

    private let laserLayer = LaserLayer()
    private var samples: [LaserSample] = []

    func render(in window: OverlayWindow, at point: CGPoint, settings: SettingsData) {
        guard let hostLayer = window.contentView?.layer else { return }

        if laserLayer.superlayer !== hostLayer {
            laserLayer.removeFromSuperlayer()
            laserLayer.contentsScale = window.backingScaleFactor
            laserLayer.zPosition = 1001 // above strokes, ring, and the dim
            hostLayer.addSublayer(laserLayer)
            samples.removeAll() // stale coords belong to the previous screen
        }

        let now = CACurrentMediaTime()
        let trail = settings.laserTrailDuration
        samples.append(LaserSample(point: point, time: now))
        samples.removeAll { now - $0.time > trail }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        laserLayer.frame = hostLayer.bounds
        laserLayer.dotDiameter = CGFloat(settings.laserDotSize)
        laserLayer.color = settings.laserColor.nsColor
        laserLayer.trailDuration = trail
        laserLayer.samples = samples
        laserLayer.now = now
        laserLayer.setNeedsDisplay()
        CATransaction.commit()
    }

    func hide() {
        laserLayer.removeFromSuperlayer()
        samples.removeAll()
    }
}

struct LaserSample {
    let point: CGPoint
    let time: CFTimeInterval
}

/// Custom-drawn layer: a tapering, age-fading comet tail plus a glowing head.
private final class LaserLayer: CALayer {

    var samples: [LaserSample] = []
    var now: CFTimeInterval = 0
    var dotDiameter: CGFloat = 10
    var color: NSColor = .systemRed
    var trailDuration: CFTimeInterval = 0.4

    override func draw(in ctx: CGContext) {
        guard !samples.isEmpty, trailDuration > 0 else { return }
        let color = self.color

        // Trail: round-capped segments between recent points, tapering and
        // fading with age (older => thinner and more transparent).
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        if samples.count >= 2 {
            for i in 1..<samples.count {
                let a = samples[i - 1].point
                let b = samples[i].point
                let age = now - samples[i].time
                let t = max(0, 1 - age / trailDuration) // 1 newest -> 0 oldest
                if t <= 0 { continue }
                ctx.setStrokeColor(color.withAlphaComponent(t * t).cgColor)
                ctx.setLineWidth(dotDiameter * (0.2 + 0.8 * t))
                ctx.move(to: a)
                ctx.addLine(to: b)
                ctx.strokePath()
            }
        }

        // Head dot with a soft glow, plus a lighter hot center.
        guard let head = samples.last?.point else { return }
        let d = dotDiameter
        let dotRect = CGRect(x: head.x - d / 2, y: head.y - d / 2, width: d, height: d)

        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: Laser.glowRadius, color: color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: dotRect)
        ctx.restoreGState()

        let c = d * 0.45
        let coreRect = CGRect(x: head.x - c / 2, y: head.y - c / 2, width: c, height: c)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.9).cgColor)
        ctx.fillEllipse(in: coreRect)
    }
}
