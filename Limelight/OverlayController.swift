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
    /// Drives the "Annotation" menu label.
    @Published private(set) var isAnnotating = false
    /// Drives the "Toolbar" menu label and the toolbar panel's visibility.
    @Published private(set) var isToolbarVisible = false
    /// The color applied to new strokes; drives the toolbar swatch selection.
    @Published private(set) var activeColor: PenColor = .red

    private var windows: [OverlayWindow] = []
    private let tracker = CursorTracker()
    private let cursorRing = CursorRing()
    private let spotlight = Spotlight()
    private var toolbarPanel: ToolbarPanel?

    /// Views in the order their most-recent strokes were drawn, so undo removes
    /// the single most recently drawn stroke across all displays.
    private var strokeOrder: [AnnotationView] = []

    init() {
        // One tracking loop drives both cursor-following features. It reads the
        // live window list each tick, so it follows display rebuilds.
        tracker.overlayWindows = { [weak self] in self?.windows ?? [] }
        tracker.onTick = { [weak self] window, point in
            guard let self else { return }
            if self.isRingVisible { self.cursorRing.render(in: window, at: point) }
            if self.isSpotlightOn { self.spotlight.render(in: window, at: point) }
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

    /// Run the shared tracking loop while either cursor-following feature is on.
    private func updateTracking() {
        if isRingVisible || isSpotlightOn {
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
    func undo() {
        guard let view = strokeOrder.popLast() else { return }
        view.undoLastStroke()
    }

    /// Remove every stroke on every display.
    func clear() {
        windows.forEach { $0.annotationView?.clearStrokes() }
        strokeOrder.removeAll()
    }

    /// Set the color used for new strokes (existing strokes keep their color).
    func setColor(_ color: PenColor) {
        activeColor = color
        windows.forEach { $0.annotationView?.strokeColor = color.nsColor }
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
            window.annotationView?.onStrokeFinished = { [weak self] view in
                self?.strokeOrder.append(view)
            }
            window.annotationView?.onEscape = { [weak self] in
                self?.stopAnnotating()
            }
        }
    }

    /// Apply the combined ring/annotation state to every window: visibility,
    /// click-through, and crosshair cursor.
    private func updateOverlayState() {
        let shouldShow = isRingVisible || isAnnotating || isSpotlightOn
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
        let wasShowing = isRingVisible || isAnnotating || isSpotlightOn
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { OverlayWindow(screen: $0) }
        strokeOrder.removeAll()
        configureWindows()
        if wasShowing { updateOverlayState() }
    }
}
