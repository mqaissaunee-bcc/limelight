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

    /// The highlighter is this many times thicker than the default width. (The
    /// default stroke width itself is a user setting; this multiple keeps the
    /// highlighter reliably thicker than the pen.)
    static let highlighterWidthMultiple: CGFloat = 4.5

    /// Live tunables. Read at draw/commit/fade time so new strokes use the
    /// current settings; existing strokes keep the values they were drawn with.
    weak var settings: Settings?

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
    // Style resolved from settings when the stroke begins (so it's stable for
    // the whole stroke even if settings change mid-drag).
    private var activeColor: NSColor = .systemRed
    private var activeWidth: CGFloat = 4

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
        let data = settings?.data ?? SettingsData()

        dragStart = point
        dragTool = currentTool
        freehandPoints = [point]
        activeColor = data.annotationColor.nsColor
        activeWidth = width(for: currentTool, data: data)

        let layer = makeStrokeLayer(for: currentTool, highlighterOpacity: data.highlighterOpacity)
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

        let stroke = Stroke(tool: dragTool, color: activeColor, width: activeWidth, geometry: geometry)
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

    private func width(for tool: DrawingTool, data: SettingsData) -> CGFloat {
        let base = CGFloat(data.annotationWidth)
        return tool == .highlighter ? base * Self.highlighterWidthMultiple : base
    }

    // MARK: - Auto-fade

    private func scheduleFade(_ item: LiveStroke) {
        let hold = settings?.data.fadeHoldDelay ?? SettingsData().fadeHoldDelay
        let work = DispatchWorkItem { [weak self, weak item] in
            guard let self, let item else { return }
            self.beginFade(item)
        }
        item.fadeWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + hold, execute: work)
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
        fade.duration = settings?.data.fadeDuration ?? SettingsData().fadeDuration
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

    private func makeStrokeLayer(for tool: DrawingTool, highlighterOpacity: Double) -> CAShapeLayer {
        let layer = CAShapeLayer()
        layer.fillColor = nil
        layer.strokeColor = activeColor.cgColor
        layer.lineWidth = activeWidth
        layer.lineCap = .round
        layer.lineJoin = .round
        layer.contentsScale = window?.backingScaleFactor ?? 2

        if tool == .highlighter {
            // Translucent, and multiply-composited so overlapping highlighter
            // strokes darken naturally.
            layer.opacity = Float(highlighterOpacity)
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
