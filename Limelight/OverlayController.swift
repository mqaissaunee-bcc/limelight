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
    /// When on, newly completed strokes fade out and remove themselves.
    @Published private(set) var isAutoFade = false
    /// Drives the "Toolbar" menu label and the toolbar panel's visibility.
    @Published private(set) var isToolbarVisible = false
    /// The active drawing tool; drives the toolbar tool selection.
    @Published private(set) var activeTool: DrawingTool = .pen

    /// The single source of truth for all tunables (colors, sizes, durations).
    let settings: Settings

    private var windows: [OverlayWindow] = []
    private let tracker = CursorTracker()
    private let cursorRing = CursorRing()
    private let spotlight = Spotlight()
    private let laser = Laser()
    private var toolbarPanel: ToolbarPanel?

    /// Strokes in draw order (by id), so undo removes the single most recently
    /// drawn stroke across all displays. Entries for strokes that have since
    /// faded or been cleared are simply skipped.
    private struct UndoEntry {
        weak var view: AnnotationView?
        let id: UUID
    }
    private var undoStack: [UndoEntry] = []

    init(settings: Settings) {
        self.settings = settings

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

    /// Advance to the next tool (⌃⌥T). The selection persists across strokes.
    func cycleTool() {
        let all = DrawingTool.allCases
        guard let index = all.firstIndex(of: activeTool) else { return }
        setTool(all[(index + 1) % all.count])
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
                self?.stopAnnotating()
            }
        }
    }

    /// Apply the combined ring/annotation state to every window: visibility,
    /// click-through, and crosshair cursor.
    private func updateOverlayState() {
        let shouldShow = isRingVisible || isAnnotating || isSpotlightOn || isLaserOn
        for window in windows {
            // Capture the mouse only while annotating; otherwise pass clicks
            // through even if the ring is on.
            window.ignoresMouseEvents = !isAnnotating
            window.keyable = isAnnotating
            window.annotationView?.isAnnotationActive = isAnnotating
            if shouldShow {
                window.orderFrontRegardless()
            } else {
                window.orderOut(nil)
            }
        }
        if isAnnotating {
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
        let wasShowing = isRingVisible || isAnnotating || isSpotlightOn || isLaserOn
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { OverlayWindow(screen: $0) }
        undoStack.removeAll()
        configureWindows()
        if wasShowing { updateOverlayState() }
    }
}
