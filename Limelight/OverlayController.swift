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
    /// The color applied to new strokes; drives the toolbar swatch selection.
    @Published private(set) var activeColor: PenColor = .red
    /// The active drawing tool; drives the toolbar tool selection.
    @Published private(set) var activeTool: DrawingTool = .pen
    /// The cursor-ring color, set independently of the pen ink color.
    @Published private(set) var ringColor: PenColor = .yellow
    /// The laser-pointer color, set independently of the ring and pen ink.
    @Published private(set) var laserColor: PenColor = .red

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

    init() {
        // One tracking loop drives both cursor-following features. It reads the
        // live window list each tick, so it follows display rebuilds.
        tracker.overlayWindows = { [weak self] in self?.windows ?? [] }
        tracker.onTick = { [weak self] window, point in
            guard let self else { return }
            if self.isRingVisible { self.cursorRing.render(in: window, at: point) }
            if self.isSpotlightOn { self.spotlight.render(in: window, at: point) }
            if self.isLaserOn { self.laser.render(in: window, at: point) }
        }
        cursorRing.color = ringColor.nsColor
        laser.color = laserColor.nsColor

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
        // The toolbar is the click-to-exit control, so always show it here.
        showToolbar()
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

    /// Set the color used for new strokes (existing strokes keep their color).
    func setColor(_ color: PenColor) {
        activeColor = color
        windows.forEach { $0.annotationView?.strokeColor = color.nsColor }
    }

    /// Set the cursor-ring color (independent of the pen ink color).
    func setRingColor(_ color: PenColor) {
        ringColor = color
        cursorRing.color = color.nsColor
    }

    /// Advance the ring color to the next palette entry.
    func cycleRingColor() {
        let all = PenColor.allCases
        guard let index = all.firstIndex(of: ringColor) else { return }
        setRingColor(all[(index + 1) % all.count])
    }

    /// Set the laser color (independent of the ring and pen ink colors).
    func setLaserColor(_ color: PenColor) {
        laserColor = color
        laser.color = color.nsColor
    }

    /// Advance the laser color to the next palette entry.
    func cycleLaserColor() {
        let all = PenColor.allCases
        guard let index = all.firstIndex(of: laserColor) else { return }
        setLaserColor(all[(index + 1) % all.count])
    }

    // MARK: - Toolbar

    func toggleToolbar() {
        isToolbarVisible ? hideToolbar() : showToolbar()
    }

    func showToolbar() {
        ensureToolbar()
        toolbarPanel?.orderFrontRegardless()
        isToolbarVisible = true
    }

    func hideToolbar() {
        toolbarPanel?.orderOut(nil)
        isToolbarVisible = false
    }

    private func ensureToolbar() {
        guard toolbarPanel == nil else { return }
        toolbarPanel = ToolbarPanel(controller: self)
    }

    // MARK: - Window management

    private func ensureWindows() {
        guard windows.isEmpty else { return }
        windows = NSScreen.screens.map { OverlayWindow(screen: $0) }
        configureWindows()
    }

    private func configureWindows() {
        for window in windows {
            window.annotationView?.strokeColor = activeColor.nsColor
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
