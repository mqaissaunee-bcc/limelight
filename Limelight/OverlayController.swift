//
//  OverlayController.swift
//  Limelight
//
//  Owns one overlay window per screen and coordinates the two features that
//  share them: the cursor ring and freehand annotation. The overlay is visible
//  when either feature is active; it only captures the mouse while annotating.
//

import AppKit
import Combine
import UniformTypeIdentifiers

@MainActor
final class OverlayController: ObservableObject {

    /// Drives the "Cursor Ring" menu label.
    @Published private(set) var isRingVisible = false
    /// Drives the "Spotlight" menu label and toolbar button.
    @Published private(set) var isSpotlightOn = false
    /// Drives the "Laser" menu label and toolbar button.
    @Published private(set) var isLaserOn = false
    /// Drives the "Annotation" menu label.
    @Published private(set) var isAnnotating = false
    /// Drives the "Whiteboard" toggle: an opaque backdrop you can draw on.
    @Published private(set) var isWhiteboardOn = false
    /// Drives the toolbar's "remove image" button.
    @Published private(set) var hasBoardImage = false
    /// When on, newly completed strokes fade out and remove themselves.
    @Published private(set) var isAutoFade = false
    /// Drives the "Toolbar" menu label and the toolbar panel's visibility.
    @Published private(set) var isToolbarVisible = false
    /// The active drawing tool; drives the toolbar tool selection.
    @Published private(set) var activeTool: DrawingTool = .pen
    /// True while a zoom region is being chosen or shown; drives the "Zoom
    /// Region" menu label and toolbar button.
    @Published private(set) var isZoomOn = false

    /// Told when the zoom becomes active or idle, so the app delegate can keep
    /// a global Escape hotkey registered for exactly that long.
    var onZoomActiveChanged: ((Bool) -> Void)?

    /// The single source of truth for all tunables (colors, sizes, durations).
    let settings: Settings

    /// Annotation state to restore when the whiteboard turns off, so the board
    /// doesn't permanently change the user's ink or annotation mode.
    private var inkBeforeBoard: RGBAColor?
    private var annotatingBeforeBoard = false

    private var windows: [OverlayWindow] = []
    private let tracker = CursorTracker()
    private let cursorRing = CursorRing()
    private let spotlight = Spotlight()
    private let laser = Laser()
    private let zoom: ZoomController
    private var toolbarPanel: ToolbarPanel?
    /// Lazily created on first LaTeX render (loads the KaTeX bundle).
    private lazy var katex = KaTeXRenderer()

    /// Strokes in draw order (by id), so undo removes the single most recently
    /// drawn stroke across all displays. Entries for strokes that have since
    /// faded or been cleared are simply skipped.
    private struct UndoEntry {
        weak var view: AnnotationView?
        let id: UUID
    }
    private var undoStack: [UndoEntry] = []

    private var cancellables: Set<AnyCancellable> = []

    init(settings: Settings) {
        self.settings = settings
        self.zoom = ZoomController(settings: settings)

        // Choosing a zoom region needs the mouse, and so does drawing: leave
        // the board and annotation first. Ink already on screen stays, and
        // shows in the zoom.
        zoom.willBeginChoosing = { [weak self] in
            guard let self else { return }
            if self.isWhiteboardOn { self.hideWhiteboard() }
            if self.isAnnotating { self.stopAnnotating() }
        }
        zoom.onActiveChanged = { [weak self] active in
            guard let self else { return }
            self.isZoomOn = active
            self.onZoomActiveChanged?(active)
        }
        // The zoom window shares the toolbar's window level; keep the toolbar
        // in front so a full-screen zoom cannot bury it.
        zoom.onDidShowZoom = { [weak self] in
            guard let self, self.isToolbarVisible else { return }
            self.toolbarPanel?.orderFrontRegardless()
        }

        // If a feature is disabled in Preferences while it's in use, retreat
        // gracefully: reset a now-hidden tool, and dismiss a hidden whiteboard.
        settings.$data
            .sink { [weak self] data in
                guard let self else { return }
                if (self.activeTool == .text && !data.showTextTool) ||
                   (self.activeTool == .math && !data.showMathTool) {
                    self.setTool(.pen)
                }
                if self.isWhiteboardOn && !data.showWhiteboard {
                    self.hideWhiteboard()
                }
            }
            .store(in: &cancellables)

        // One tracking loop drives the cursor-following features. It reads the
        // live window list each tick (so it follows display rebuilds) and the
        // live settings (so tuning changes apply immediately).
        tracker.overlayWindows = { [weak self] in self?.windows ?? [] }
        tracker.onTick = { [weak self] window, point in
            guard let self else { return }
            let data = self.settings.data
            if self.isRingVisible { self.cursorRing.render(in: window, at: point, settings: data) }
            if self.isSpotlightOn { self.spotlight.render(in: window, at: point, settings: data) }
            if self.isLaserOn { self.laser.render(in: window, at: point, settings: data) }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: - Cursor ring

    func toggleRing() {
        isRingVisible ? hideRing() : showRing()
    }

    func showRing() {
        ensureWindows()
        isRingVisible = true
        updateOverlayState()
        updateTracking()
    }

    func hideRing() {
        isRingVisible = false
        cursorRing.hide()
        updateTracking()
        updateOverlayState()
    }

    // MARK: - Spotlight

    func toggleSpotlight() {
        isSpotlightOn ? hideSpotlight() : showSpotlight()
    }

    func showSpotlight() {
        ensureWindows()
        isSpotlightOn = true
        updateOverlayState()
        updateTracking()
    }

    func hideSpotlight() {
        isSpotlightOn = false
        spotlight.hide()
        updateTracking()
        updateOverlayState()
    }

    // MARK: - Laser pointer

    func toggleLaser() {
        isLaserOn ? hideLaser() : showLaser()
    }

    func showLaser() {
        ensureWindows()
        isLaserOn = true
        updateOverlayState()
        updateTracking()
    }

    func hideLaser() {
        isLaserOn = false
        laser.hide()
        updateTracking()
        updateOverlayState()
    }

    /// Run the shared tracking loop while any cursor-following feature is on.
    private func updateTracking() {
        if isRingVisible || isSpotlightOn || isLaserOn {
            tracker.start()
        } else {
            tracker.stop()
        }
    }

    // MARK: - Zoom region

    /// ⌃⌥M: start choosing what to zoom, or close the zoom that is up.
    func toggleZoom() {
        zoom.toggle()
    }

    /// Close the zoom (or cancel choosing). Bound to Escape while one is up.
    func endZoom() {
        zoom.stop()
    }

    // MARK: - Annotation

    func toggleAnnotation() {
        isAnnotating ? stopAnnotating() : startAnnotating()
    }

    func startAnnotating() {
        ensureWindows()
        isAnnotating = true
        updateOverlayState()
        // Toolbar visibility is intentionally decoupled from annotation mode:
        // the bar only appears when the user summons it (⌃⌥H or the menu).
    }

    func stopAnnotating() {
        isAnnotating = false
        updateOverlayState()
    }

    /// True whenever the overlay should capture the mouse for drawing: plain
    /// annotation over the screen, or the opaque whiteboard.
    var isDrawingActive: Bool { isAnnotating || isWhiteboardOn }

    // MARK: - Whiteboard

    func toggleWhiteboard() {
        isWhiteboardOn ? hideWhiteboard() : showWhiteboard()
    }

    func showWhiteboard() {
        ensureWindows()
        // The board is a drawing surface, so turn annotation on with it (saving
        // the prior state to restore when the board is dismissed).
        annotatingBeforeBoard = isAnnotating
        if inkBeforeBoard == nil { inkBeforeBoard = settings.data.annotationColor }
        isWhiteboardOn = true
        isAnnotating = true
        adaptInkToBackdrop()
        updateOverlayState()
    }

    func hideWhiteboard() {
        isWhiteboardOn = false
        isAnnotating = annotatingBeforeBoard
        if let saved = inkBeforeBoard {
            settings.data.annotationColor = saved
            inkBeforeBoard = nil
        }
        windows.forEach { $0.annotationView?.backdropImage = nil }
        hasBoardImage = false
        updateOverlayState()
    }

    /// Change the backdrop color, applying it live (and re-adapting ink) if the
    /// board is showing.
    func setWhiteboardColor(_ color: RGBAColor) {
        settings.data.whiteboardColor = color
        if isWhiteboardOn {
            adaptInkToBackdrop()
            windows.forEach { $0.annotationView?.backdropColor = color.nsColor }
        }
    }

    /// Keep the pen legible against the board: switch to white ink on a dark
    /// board (and back to a dark default on a light board) — but only when the
    /// current ink would be low-contrast, so a deliberate choice (e.g. yellow on
    /// black) is preserved.
    private func adaptInkToBackdrop() {
        let backdrop = settings.data.whiteboardColor
        let ink = settings.data.annotationColor
        if backdrop.isLight {
            if ink.isLight { settings.data.annotationColor = .systemRed }
        } else {
            if !ink.isLight { settings.data.annotationColor = .white }
        }
    }

    // MARK: - Board image

    /// Place (or clear) an image on the board under the cursor's display. A
    /// non-nil image turns the board on if it isn't already.
    func setBoardImage(_ image: NSImage?) {
        if image != nil && !isWhiteboardOn { showWhiteboard() }
        let cursor = NSEvent.mouseLocation
        let target = windows.first(where: { NSMouseInRect(cursor, $0.frame, false) }) ?? windows.first
        for window in windows {
            window.annotationView?.backdropImage = (window === target) ? image : nil
        }
        hasBoardImage = (image != nil)
    }

    /// Pick an image file and place it on the board. The overlay and toolbar
    /// float above normal windows, which would bury the open panel, so hide them
    /// for the duration of the modal and restore afterward.
    func importBoardImageFromFile() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }

        windows.forEach { $0.orderOut(nil) }
        toolbarPanel?.orderOut(nil)

        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .pdf]
        panel.message = "Choose an image to annotate on the whiteboard"
        let response = panel.runModal()

        // Restore the overlay and toolbar.
        updateOverlayState()
        if isToolbarVisible { toolbarPanel?.orderFrontRegardless() }

        if response == .OK, let url = panel.url, let image = NSImage(contentsOf: url) {
            setBoardImage(image)
        }
    }

    // MARK: - Export

    /// Copy the current board (image + annotations) to the clipboard.
    func copyBoardToClipboard() {
        guard let image = targetBoardView()?.snapshotImage() else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.writeObjects([image])
    }

    /// Save the current board to a PNG. Hides the overlay/toolbar for the save
    /// panel, same as the image importer.
    func saveBoardToFile() {
        guard let data = targetBoardView()?.snapshotPNG() else { return }

        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        windows.forEach { $0.orderOut(nil) }
        toolbarPanel?.orderOut(nil)

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = Self.defaultExportName()
        panel.message = "Save the annotated board as a PNG"
        let response = panel.runModal()

        updateOverlayState()
        if isToolbarVisible { toolbarPanel?.orderFrontRegardless() }

        if response == .OK, let url = panel.url {
            try? data.write(to: url)
        }
    }

    /// The annotation view on the display under the cursor.
    private func targetBoardView() -> AnnotationView? {
        let cursor = NSEvent.mouseLocation
        let target = windows.first(where: { NSMouseInRect(cursor, $0.frame, false) }) ?? windows.first
        return target?.annotationView
    }

    private static func defaultExportName() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        return "Limelight \(formatter.string(from: Date())).png"
    }

    /// Remove the single most recently drawn stroke (across all displays).
    /// Skips entries whose stroke has already faded or been cleared.
    func undo() {
        while let entry = undoStack.popLast() {
            if let view = entry.view, view.removeStroke(id: entry.id) {
                return
            }
        }
    }

    /// Remove every stroke on every display.
    func clear() {
        windows.forEach { $0.annotationView?.clearStrokes() }
        undoStack.removeAll()
    }

    // MARK: - Auto-fade

    func toggleAutoFade() {
        isAutoFade.toggle()
        windows.forEach { $0.annotationView?.autoFadeEnabled = isAutoFade }
    }

    // MARK: - Drawing tool

    func setTool(_ tool: DrawingTool) {
        activeTool = tool
        windows.forEach { $0.annotationView?.tool = tool }
    }

    /// Insert a symbol from the math palette into the active text entry.
    func insertMathSymbol(_ string: String) {
        windows.forEach { $0.annotationView?.insertAtCursor(string) }
    }

    /// Advance to the next tool (⌃⌥T), skipping tools disabled in Preferences.
    func cycleTool() {
        let all = DrawingTool.allCases.filter(isToolEnabled)
        guard !all.isEmpty else { return }
        guard let index = all.firstIndex(of: activeTool) else {
            setTool(all[0]); return
        }
        setTool(all[(index + 1) % all.count])
    }

    /// Whether a tool is available (Text/Math can be hidden to simplify the bar).
    func isToolEnabled(_ tool: DrawingTool) -> Bool {
        switch tool {
        case .text: return settings.data.showTextTool
        case .math: return settings.data.showMathTool
        default:    return true
        }
    }

    // MARK: - Toolbar

    func toggleToolbar() {
        isToolbarVisible ? hideToolbar() : showToolbar()
    }

    func showToolbar() {
        ensureToolbar()
        toolbarPanel?.present()
        isToolbarVisible = true
        settings.data.toolbarVisible = true
    }

    func hideToolbar() {
        toolbarPanel?.dismiss()
        isToolbarVisible = false
        settings.data.toolbarVisible = false
    }

    /// Reopen the toolbar at launch if it was visible when the app last quit.
    func restoreToolbar() {
        if settings.data.toolbarVisible {
            showToolbar()
        }
    }

    private func ensureToolbar() {
        guard toolbarPanel == nil else { return }
        toolbarPanel = ToolbarPanel(controller: self, settings: settings)
    }

    // MARK: - Window management

    private func ensureWindows() {
        guard windows.isEmpty else { return }
        windows = NSScreen.screens.map { OverlayWindow(screen: $0) }
        configureWindows()
    }

    private func configureWindows() {
        for window in windows {
            window.annotationView?.settings = settings
            window.annotationView?.tool = activeTool
            window.annotationView?.autoFadeEnabled = isAutoFade
            window.annotationView?.onStrokeFinished = { [weak self] strokeView, id in
                self?.undoStack.append(UndoEntry(view: strokeView, id: id))
            }
            window.annotationView?.onEscape = { [weak self] in
                guard let self else { return }
                // On a whiteboard, Escape dismisses the whole board (restoring
                // annotation/ink state); otherwise it just exits annotation.
                if self.isWhiteboardOn { self.hideWhiteboard() } else { self.stopAnnotating() }
            }
            window.annotationView?.onPasteImage = { [weak self] image in
                self?.setBoardImage(image)
            }
            window.annotationView?.onCommitLatex = { [weak self] view, latex, anchor, size, color in
                self?.katex.render(latex: latex, fontSize: size, color: color) { image in
                    guard let image else { return }
                    view.placeEquation(image, at: anchor)
                }
            }
        }
    }

    /// Apply the combined ring/annotation state to every window: visibility,
    /// click-through, and crosshair cursor.
    private func updateOverlayState() {
        let drawing = isDrawingActive
        let shouldShow = isRingVisible || isSpotlightOn || isLaserOn || drawing
        for window in windows {
            // Capture the mouse while drawing (annotation or whiteboard);
            // otherwise pass clicks through even if the ring is on.
            window.ignoresMouseEvents = !drawing
            window.keyable = drawing
            window.annotationView?.isAnnotationActive = drawing
            window.annotationView?.backdropColor = isWhiteboardOn ? settings.data.whiteboardColor.nsColor : nil
            if shouldShow {
                window.orderFrontRegardless()
            } else {
                window.orderOut(nil)
            }
        }
        if drawing {
            makeAnnotationWindowKey()
        }
    }

    /// Make the overlay under the cursor key so the Escape key can reach it.
    /// (The global hotkey is the primary exit; this is the secondary safety.)
    private func makeAnnotationWindowKey() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        let cursor = NSEvent.mouseLocation
        let target = windows.first(where: { NSMouseInRect(cursor, $0.frame, false) }) ?? windows.first
        guard let target else { return }
        target.makeKeyAndOrderFront(nil)
        target.makeFirstResponder(target.annotationView)
    }

    /// Rebuild overlays when displays are added/removed or rearranged. Existing
    /// strokes live in the old windows and are dropped with them.
    @objc private func screenParametersChanged() {
        // The zoom was laid out for the old displays; close it rather than
        // show the wrong place.
        zoom.stop()
        let wasShowing = isRingVisible || isSpotlightOn || isLaserOn || isDrawingActive
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { OverlayWindow(screen: $0) }
        undoStack.removeAll()
        configureWindows()
        if wasShowing { updateOverlayState() }
    }
}
