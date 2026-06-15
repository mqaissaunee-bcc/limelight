//
//  AnnotationView.swift
//  Limelight
//
//  Layer-backed canvas filling an overlay window. Captures mouse drags into
//  freehand strokes, rendering each as its own CAShapeLayer so undo/clear can
//  add and remove whole strokes without flattening to a bitmap. Also hosts the
//  cursor ring layer (added as a sublayer by CursorRing).
//

import AppKit

final class AnnotationView: NSView {

    // MARK: - Default stroke style (tweak these freely)

    static let defaultColor: NSColor = .systemRed
    static let strokeWidth: CGFloat = 4

    /// Color applied to NEW strokes. Set by the controller when a toolbar swatch
    /// is chosen; existing strokes keep their own stored color.
    var strokeColor: NSColor = AnnotationView.defaultColor

    // MARK: - State

    /// True while annotation mode is on; gates the crosshair cursor.
    var isAnnotationActive = false {
        didSet { window?.invalidateCursorRects(for: self) }
    }

    /// Notifies the controller when a stroke finishes, so undo can be sequenced
    /// across multiple displays in the order strokes were actually drawn.
    var onStrokeFinished: ((AnnotationView) -> Void)?

    /// Invoked when Escape is pressed: a second safety to exit annotation mode.
    var onEscape: (() -> Void)?

    private var strokes: [Stroke] = []
    private var strokeLayers: [CAShapeLayer] = []

    private var activePath: NSBezierPath?
    private var activeLayer: CAShapeLayer?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Keyboard (Escape to exit)

    // Only accept focus while annotating, so we don't hold the keyboard
    // otherwise.
    override var acceptsFirstResponder: Bool { isAnnotationActive }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape
            onEscape?()
        }
        // Swallow other keys while annotating rather than beeping.
    }

    // MARK: - Crosshair cursor

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        // .activeAlways so cursorUpdate fires even though this window is never key.
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.cursorUpdate, .activeAlways, .inVisibleRect],
            owner: self
        ))
    }

    override func cursorUpdate(with event: NSEvent) {
        if isAnnotationActive {
            NSCursor.crosshair.set()
        } else {
            super.cursorUpdate(with: event)
        }
    }

    override func resetCursorRects() {
        if isAnnotationActive {
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    // MARK: - Drawing

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)

        let path = NSBezierPath()
        path.lineWidth = Self.strokeWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: point)

        let layer = makeStrokeLayer(color: strokeColor, width: Self.strokeWidth)
        self.layer?.addSublayer(layer)

        activePath = path
        activeLayer = layer
        NSCursor.crosshair.set()
        renderActiveStroke()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let activePath else { return }
        activePath.line(to: convert(event.locationInWindow, from: nil))
        renderActiveStroke()
    }

    override func mouseUp(with event: NSEvent) {
        guard let activePath, let activeLayer else { return }
        strokes.append(Stroke(path: activePath, color: strokeColor, width: Self.strokeWidth))
        strokeLayers.append(activeLayer)
        self.activePath = nil
        self.activeLayer = nil
        onStrokeFinished?(self)
    }

    /// Push the in-progress path into its layer with implicit animations off so
    /// the stroke tracks the cursor live, with no lag or easing.
    private func renderActiveStroke() {
        guard let activePath, let activeLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        activeLayer.path = activePath.quartzPath
        CATransaction.commit()
    }

    // MARK: - Undo / Clear

    func undoLastStroke() {
        guard !strokes.isEmpty else { return }
        strokes.removeLast()
        strokeLayers.removeLast().removeFromSuperlayer()
    }

    func clearStrokes() {
        strokeLayers.forEach { $0.removeFromSuperlayer() }
        strokeLayers.removeAll()
        strokes.removeAll()
        // Drop any stroke still in progress, too.
        activeLayer?.removeFromSuperlayer()
        activeLayer = nil
        activePath = nil
    }

    // MARK: - Helpers

    private func makeStrokeLayer(color: NSColor, width: CGFloat) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.fillColor = nil
        layer.strokeColor = color.cgColor
        layer.lineWidth = width
        layer.lineCap = .round
        layer.lineJoin = .round
        layer.contentsScale = window?.backingScaleFactor ?? 2
        return layer
    }
}

extension NSBezierPath {
    /// CGPath bridge for CAShapeLayer. NSBezierPath.cgPath is macOS 14+, so we
    /// convert manually to keep the macOS 13 deployment target.
    var quartzPath: CGPath {
        let path = CGMutablePath()
        var points = [NSPoint](repeating: .zero, count: 3)
        for index in 0..<elementCount {
            switch element(at: index, associatedPoints: &points) {
            case .moveTo:
                path.move(to: points[0])
            case .lineTo:
                path.addLine(to: points[0])
            case .curveTo:
                path.addCurve(to: points[2], control1: points[0], control2: points[1])
            case .closePath:
                path.closeSubpath()
            @unknown default:
                break
            }
        }
        return path
    }
}
