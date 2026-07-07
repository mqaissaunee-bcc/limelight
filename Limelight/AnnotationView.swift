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

final class AnnotationView: NSView, NSTextViewDelegate {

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

    /// Opaque whiteboard backing, or nil for a transparent overlay. Painted on
    /// the root layer so it sits beneath every stroke sublayer.
    var backdropColor: NSColor? {
        didSet { layer?.backgroundColor = backdropColor?.cgColor }
    }

    /// An image to annotate on the whiteboard. Sits above the backdrop color and
    /// below every stroke, aspect-fit within the display (board color letterboxes
    /// around it).
    var backdropImage: NSImage? {
        didSet { updateImageLayer() }
    }

    /// Invoked when the user pastes (⌘V) an image while drawing.
    var onPasteImage: ((NSImage) -> Void)?

    private let imageLayer = CALayer()

    /// Notifies the controller when a stroke finishes (with its id) so undo can
    /// be sequenced across displays in the order strokes were actually drawn.
    var onStrokeFinished: ((AnnotationView, UUID) -> Void)?

    /// Invoked when Escape is pressed: a second safety to exit annotation mode.
    var onEscape: (() -> Void)?

    private var strokes: [LiveStroke] = []
    private var texts: [LiveText] = []

    // In-progress text entry.
    private var editingText: TextEntryView?
    private var textAnchor: CGPoint = .zero
    private var entryFont: NSFont = .systemFont(ofSize: 32)
    /// Whether the current entry expands LaTeX shorthand on commit (math tool).
    private var entryExpandsMath = false
    /// Whether the current entry renders full LaTeX via KaTeX (vs. Unicode).
    private var entryLatex = false

    /// Requests a KaTeX render of committed LaTeX: (view, latex, anchor top-left,
    /// point size, color). The controller renders and calls back placeEquation.
    var onCommitLatex: ((AnnotationView, String, CGPoint, CGFloat, NSColor) -> Void)?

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
            return
        }
        // ⌘V pastes an image onto the board.
        if event.modifierFlags.contains(.command),
           event.charactersIgnoringModifiers?.lowercased() == "v" {
            if let image = NSPasteboard.general
                .readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage {
                onPasteImage?(image)
            }
            return
        }
        // Swallow other keys while annotating rather than beeping.
    }

    // MARK: - Board image

    private func updateImageLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let image = backdropImage,
           let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            imageLayer.contents = cg
            imageLayer.contentsGravity = .resizeAspect
            imageLayer.contentsScale = window?.backingScaleFactor ?? 2
            imageLayer.frame = bounds
            if imageLayer.superlayer == nil {
                // Index 0: beneath every stroke, above the backdrop color.
                layer?.insertSublayer(imageLayer, at: 0)
            }
        } else {
            imageLayer.contents = nil
            imageLayer.removeFromSuperlayer()
        }
        CATransaction.commit()
    }

    override func layout() {
        super.layout()
        imageLayer.frame = bounds
    }

    // MARK: - Export

    /// Render the board (backdrop, image, and strokes) at full backing
    /// resolution. On a transparent overlay this yields the ink over alpha.
    func snapshotImage() -> NSImage? {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: rep)
        let image = NSImage(size: bounds.size)
        image.addRepresentation(rep)
        return image
    }

    func snapshotPNG() -> Data? {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else { return nil }
        cacheDisplay(in: bounds, to: rep)
        return rep.representation(using: .png, properties: [:])
    }

    // MARK: - Text tool

    /// Start editing a new text label anchored (top-left) at `point`.
    private func beginTextEntry(at point: CGPoint, expandMath: Bool = false) {
        let data = settings?.data ?? SettingsData()
        let font = NSFont.systemFont(ofSize: CGFloat(data.textFontSize))
        entryFont = font
        entryExpandsMath = expandMath
        entryLatex = expandMath && data.mathUsesLatex
        textAnchor = point

        let field = TextEntryView(frame: NSRect(x: point.x, y: point.y - font.pointSize * 1.5,
                                                width: 120, height: font.pointSize * 1.5))
        field.font = font
        field.textColor = data.annotationColor.nsColor
        field.insertionPointColor = data.annotationColor.nsColor
        field.isRichText = false
        field.drawsBackground = true
        field.backgroundColor = NSColor.gray.withAlphaComponent(0.18)
        field.textContainerInset = NSSize(width: 3, height: 2)
        field.isHorizontallyResizable = true
        field.isVerticallyResizable = true
        field.textContainer?.widthTracksTextView = false
        field.textContainer?.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                                    height: CGFloat.greatestFiniteMagnitude)
        field.delegate = self
        field.onCommit = { [weak self] in self?.commitTextEntry() }
        field.onCancel = { [weak self] in self?.cancelTextEntry() }

        addSubview(field)
        editingText = field
        window?.makeFirstResponder(field)
        resizeTextEntry()
    }

    func textDidChange(_ notification: Notification) {
        resizeTextEntry()
    }

    /// Grow the editor to fit its text, keeping the top-left anchored at the
    /// click point (the view is not flipped, so the origin drops as it grows).
    private func resizeTextEntry() {
        guard let field = editingText,
              let manager = field.layoutManager,
              let container = field.textContainer else { return }
        manager.ensureLayout(for: container)
        let used = manager.usedRect(for: container).size
        let inset = field.textContainerInset
        let width = max(used.width + inset.width * 2 + 6, 44)
        let height = max(used.height + inset.height * 2, entryFont.pointSize * 1.5)
        field.setFrameSize(NSSize(width: width, height: height))
        field.setFrameOrigin(NSPoint(x: textAnchor.x, y: textAnchor.y - height))
    }

    /// Bake the edited text into a CATextLayer (dropping empty entries) and
    /// register it in the undo pipeline like a stroke.
    private func commitTextEntry() {
        guard let field = editingText else { return }
        editingText = nil
        let raw = field.string
        let frame = field.frame
        let textColor = field.textColor ?? .white
        let font = field.font ?? entryFont
        field.removeFromSuperview()
        window?.makeFirstResponder(self)

        // Math tool in LaTeX mode: render via KaTeX (async → placeEquation).
        if entryLatex {
            let latex = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !latex.isEmpty else { return }
            onCommitLatex?(self, latex, textAnchor, font.pointSize, textColor)
            return
        }

        let string = entryExpandsMath ? MathSymbols.expand(raw) : raw
        let color = textColor.cgColor

        guard !string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        let textLayer = CATextLayer()
        textLayer.string = string
        textLayer.font = font
        textLayer.fontSize = font.pointSize
        textLayer.foregroundColor = color
        textLayer.isWrapped = true
        textLayer.alignmentMode = .left
        textLayer.contentsScale = window?.backingScaleFactor ?? 2
        textLayer.frame = frame
        layer?.addSublayer(textLayer)

        let item = LiveText(layer: textLayer)
        texts.append(item)
        onStrokeFinished?(self, item.id)
    }

    private func cancelTextEntry() {
        editingText?.removeFromSuperview()
        editingText = nil
        window?.makeFirstResponder(self)
    }

    /// Place a rendered equation image (top-left at `anchor`) and register it in
    /// the undo pipeline like a text label.
    func placeEquation(_ image: NSImage, at anchor: CGPoint) {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return }
        let size = image.size
        let equationLayer = CALayer()
        equationLayer.contents = cg
        equationLayer.contentsGravity = .resizeAspect
        equationLayer.contentsScale = window?.backingScaleFactor ?? 2
        // Anchor is top-left; the view is not flipped, so drop the origin.
        equationLayer.frame = CGRect(x: anchor.x, y: anchor.y - size.height,
                                     width: size.width, height: size.height)
        layer?.addSublayer(equationLayer)

        let item = LiveText(layer: equationLayer)
        texts.append(item)
        onStrokeFinished?(self, item.id)
    }

    /// Insert a symbol from the math palette into the active entry, keeping the
    /// entry focused so typing can continue. No-op if nothing is being edited.
    func insertAtCursor(_ string: String) {
        guard let field = editingText else { return }
        field.insertText(string, replacementRange: field.selectedRange())
        resizeTextEntry()
        window?.makeKey()
        window?.makeFirstResponder(field)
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

        // Clicking anywhere commits an in-progress text entry first.
        if editingText != nil { commitTextEntry() }
        // The text/math tools place a typed label instead of starting a drag.
        if tool.usesTextEntry {
            beginTextEntry(at: point, expandMath: tool.isMath)
            return
        }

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
        case .text, .math:
            return .segment(start: start, end: current) // never used; text doesn't drag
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
        if let index = strokes.firstIndex(where: { $0.id == id }) {
            let item = strokes.remove(at: index)
            item.fadeWork?.cancel()
            item.layer.removeFromSuperlayer()
            return true
        }
        if let index = texts.firstIndex(where: { $0.id == id }) {
            texts.remove(at: index).layer.removeFromSuperlayer()
            return true
        }
        return false
    }

    func clearStrokes() {
        for item in strokes {
            item.fadeWork?.cancel()
            item.layer.removeFromSuperlayer()
        }
        strokes.removeAll()
        for item in texts {
            item.layer.removeFromSuperlayer()
        }
        texts.removeAll()
        cancelTextEntry()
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

/// One committed text label or rendered equation: its id and layer (a text
/// layer, or an image layer for KaTeX output). A reference type so it can be
/// removed by identity from the undo pipeline, like LiveStroke.
private final class LiveText {
    let id = UUID()
    let layer: CALayer

    init(layer: CALayer) {
        self.layer = layer
    }
}
