//
//  AnnotationView.swift
//  Limelight
//
//  Layer-backed canvas filling an overlay window. Captures mouse drags into
//  freehand strokes, rendering each as its own CAShapeLayer so undo/clear can
//  add and remove whole strokes without flattening to a bitmap. Also hosts the
//  cursor ring / spotlight / laser layers (added as sublayers by their renderers).
//
//  Strokes are stored as identity-bearing objects (LiveStroke) so a stroke that
//  removes itself after auto-fading never corrupts index-based bookkeeping.
//

import AppKit

final class AnnotationView: NSView {

    // MARK: - Default stroke style (tweak these freely)

    static let defaultColor: NSColor = .systemRed
    /// Width used by the pen and all shape tools.
    static let penWidth: CGFloat = 4
    /// Width used by the highlighter (thicker than the pen).
    static let highlighterWidth: CGFloat = 18
    /// Opacity of highlighter strokes, 0...1.
    static let highlighterOpacity: CGFloat = 0.35

    // MARK: - Auto-fade timing (tweak these freely)

    /// How long a stroke stays fully visible before it begins to fade.
    static let fadeHoldDelay: TimeInterval = 2.5
    /// How long the fade-to-transparent animation runs.
    static let fadeDuration: TimeInterval = 1.0

    /// Color applied to NEW strokes. Set by the controller when a toolbar swatch
    /// is chosen; existing strokes keep their own stored color.
    var strokeColor: NSColor = AnnotationView.defaultColor

    /// The active drawing tool. Set by the controller; persists across strokes.
    var tool: DrawingTool = .pen

    /// When true, strokes completed from now on fade out on their own. Toggling
    /// this does not affect already-drawn strokes (they keep their fate).
    var autoFadeEnabled = false

    // MARK: - State

    /// True while annotation mode is on; gates the crosshair cursor.
    var isAnnotationActive = false {
        didSet { window?.invalidateCursorRects(for: self) }
    }

    /// Notifies the controller when a stroke finishes (with its id) so undo can
    /// be sequenced across displays in the order strokes were actually drawn.
    var onStrokeFinished: ((AnnotationView, UUID) -> Void)?

    /// Invoked when Escape is pressed: a second safety to exit annotation mode.
    var onEscape: (() -> Void)?

    private var strokes: [LiveStroke] = []

    // In-progress drag state.
    private var dragStart: CGPoint?
    private var dragTool: DrawingTool?
    private var freehandPoints: [CGPoint] = []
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
        let currentTool = tool

        dragStart = point
        dragTool = currentTool
        freehandPoints = [point]

        let layer = makeStrokeLayer(for: currentTool)
        self.layer?.addSublayer(layer)
        activeLayer = layer

        NSCursor.crosshair.set()
        renderActive(current: point)
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragStart != nil, let dragTool else { return }
        let point = convert(event.locationInWindow, from: nil)
        if dragTool.isFreehand { freehandPoints.append(point) }
        renderActive(current: point)
    }

    override func mouseUp(with event: NSEvent) {
        guard let dragStart, let dragTool, let activeLayer else { return }
        let point = convert(event.locationInWindow, from: nil)
        if dragTool.isFreehand { freehandPoints.append(point) }

        let geometry = geometry(for: dragTool, start: dragStart, current: point)
        activeLayer.path = StrokePath.cgPath(tool: dragTool, geometry: geometry)

        let stroke = Stroke(tool: dragTool, color: strokeColor, width: width(for: dragTool), geometry: geometry)
        let item = LiveStroke(stroke: stroke, layer: activeLayer)
        strokes.append(item)

        self.dragStart = nil
        self.dragTool = nil
        self.activeLayer = nil
        self.freehandPoints = []

        onStrokeFinished?(self, item.id)

        // Only strokes completed while the mode is on are scheduled to fade.
        if autoFadeEnabled {
            scheduleFade(item)
        }
    }

    /// Update the in-progress shape live (rubber-band) with implicit animations
    /// off so it tracks the cursor with no lag or easing.
    private func renderActive(current point: CGPoint) {
        guard let activeLayer, let dragTool, let dragStart else { return }
        let geometry = geometry(for: dragTool, start: dragStart, current: point)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        activeLayer.path = StrokePath.cgPath(tool: dragTool, geometry: geometry)
        CATransaction.commit()
    }

    private func geometry(for tool: DrawingTool, start: CGPoint, current: CGPoint) -> StrokeGeometry {
        switch tool {
        case .pen, .highlighter:
            return .freehand(freehandPoints)
        case .line, .arrow:
            return .segment(start: start, end: current)
        case .rectangle, .ellipse:
            return .rect(normalizedRect(start, current))
        }
    }

    private func normalizedRect(_ a: CGPoint, _ b: CGPoint) -> CGRect {
        CGRect(x: min(a.x, b.x), y: min(a.y, b.y),
               width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    private func width(for tool: DrawingTool) -> CGFloat {
        tool == .highlighter ? Self.highlighterWidth : Self.penWidth
    }

    // MARK: - Auto-fade

    private func scheduleFade(_ item: LiveStroke) {
        let work = DispatchWorkItem { [weak self, weak item] in
            guard let self, let item else { return }
            self.beginFade(item)
        }
        item.fadeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.fadeHoldDelay, execute: work)
    }

    private func beginFade(_ item: LiveStroke) {
        // Bail if it was already removed (undo / clear) during the hold.
        guard strokes.contains(where: { $0 === item }) else { return }

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak item] in
            guard let self, let item else { return }
            self.removeFaded(item)
        }
        let fade = CABasicAnimation(keyPath: "opacity")
        // Start from the layer's base opacity (1 for most tools, less for the
        // translucent highlighter) so it fades smoothly to nothing.
        fade.fromValue = item.layer.opacity
        fade.toValue = 0.0
        fade.duration = Self.fadeDuration
        fade.isRemovedOnCompletion = false
        fade.fillMode = .forwards
        item.layer.add(fade, forKey: "autoFade")
        CATransaction.commit()
    }

    /// Remove a stroke once its fade animation has finished.
    private func removeFaded(_ item: LiveStroke) {
        guard let index = strokes.firstIndex(where: { $0 === item }) else { return }
        strokes.remove(at: index)
        item.layer.removeFromSuperlayer()
    }

    // MARK: - Undo / Clear

    /// Remove the stroke with this id if it is still present. Returns whether a
    /// stroke was actually removed (false if it had already faded away), so the
    /// controller's undo can skip dead entries.
    @discardableResult
    func removeStroke(id: UUID) -> Bool {
        guard let index = strokes.firstIndex(where: { $0.id == id }) else { return false }
        let item = strokes.remove(at: index)
        item.fadeWork?.cancel()
        item.layer.removeFromSuperlayer()
        return true
    }

    func clearStrokes() {
        for item in strokes {
            item.fadeWork?.cancel()
            item.layer.removeFromSuperlayer()
        }
        strokes.removeAll()
        // Drop any stroke still in progress, too.
        activeLayer?.removeFromSuperlayer()
        activeLayer = nil
        dragStart = nil
        dragTool = nil
        freehandPoints = []
    }

    // MARK: - Helpers

    private func makeStrokeLayer(for tool: DrawingTool) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.fillColor = nil
        layer.strokeColor = strokeColor.cgColor
        layer.lineWidth = width(for: tool)
        layer.lineCap = .round
        layer.lineJoin = .round
        layer.contentsScale = window?.backingScaleFactor ?? 2

        if tool == .highlighter {
            // Translucent, and multiply-composited so overlapping highlighter
            // strokes darken naturally.
            layer.opacity = Float(Self.highlighterOpacity)
            layer.compositingFilter = "multiplyBlendMode"
        }
        return layer
    }
}

/// One completed stroke: its data, its layer, and any pending fade timer.
/// A reference type so it can be removed by identity, not by index.
private final class LiveStroke {
    let id = UUID()
    let stroke: Stroke
    let layer: CAShapeLayer
    var fadeWork: DispatchWorkItem?

    init(stroke: Stroke, layer: CAShapeLayer) {
        self.stroke = stroke
        self.layer = layer
    }
}
