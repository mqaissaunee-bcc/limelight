//
//  ZoomController.swift
//  Limelight
//
//  Zoom Region: drag a rectangle and that part of the screen is shown enlarged,
//  live, until Escape. The rectangle stays where it was drawn, so scrolling the
//  app underneath scrolls the enlarged copy too.
//
//  Three states: idle -> choosing (dragging the rectangle) -> zoomed. There is
//  always a way back to idle: Escape, the zoom shortcut again, or the menu. If
//  the capture cannot start, or the system stops it, the zoom closes itself
//  rather than leave a dead window on screen.
//

import AppKit
import CoreGraphics

@MainActor
final class ZoomController {

    enum State { case idle, choosing, zoomed }

    private(set) var state: State = .idle {
        didSet {
            let wasActive = oldValue != .idle
            let isActive = state != .idle
            if wasActive != isActive { onActiveChanged?(isActive) }
        }
    }

    /// Called just before the rectangle is chosen, so the owner can leave any
    /// mode that also needs the mouse (annotation, the whiteboard).
    var willBeginChoosing: (() -> Void)?
    /// Called when the zoom becomes active (choosing or zoomed) or idle again.
    /// While active, the owner keeps a global Escape hotkey registered.
    var onActiveChanged: ((Bool) -> Void)?
    /// Called after the zoom window appears, so the owner can restack its own
    /// floating windows above it.
    var onDidShowZoom: (() -> Void)?

    private let settings: Settings

    private var selectionWindows: [ZoomSelectionWindow] = []
    private var panel: ZoomPanel?
    private var outline: ZoomOutlineWindow?
    private var capture: ZoomCapture?
    /// Bumped whenever a zoom starts or ends, so a capture that finishes
    /// starting after the zoom was closed can tell it is no longer wanted.
    private var generation = 0

    /// The accent for the selection rectangle, the outline and the panel edge.
    private let accent = RGBAColor.systemYellow.nsColor

    private static let askedForAccessKey = "Limelight.Zoom.askedForScreenRecording"

    init(settings: Settings) {
        self.settings = settings
    }

    // MARK: - Public API

    /// The zoom shortcut: start choosing, or close whatever is up.
    func toggle() {
        switch state {
        case .idle: beginChoosing()
        case .choosing, .zoomed: stop()
        }
    }

    /// Close everything and go back to idle. Safe to call in any state.
    func stop() {
        generation += 1
        closeSelectionWindows()
        capture?.stop()
        capture = nil
        panel?.orderOut(nil)
        panel = nil
        outline?.orderOut(nil)
        outline = nil
        state = .idle
    }

    // MARK: - Choosing

    private func beginChoosing() {
        guard hasScreenRecordingAccess() else { return }
        willBeginChoosing?()

        selectionWindows = NSScreen.screens.map { screen in
            ZoomSelectionWindow(screen: screen, accent: accent) { [weak self] rect in
                self?.finishChoosing(rect, on: screen)
            }
        }
        selectionWindows.forEach { $0.orderFrontRegardless() }
        state = .choosing
    }

    private func closeSelectionWindows() {
        selectionWindows.forEach { $0.orderOut(nil) }
        selectionWindows.removeAll()
    }

    private func finishChoosing(_ rect: CGRect?, on screen: NSScreen) {
        guard state == .choosing else { return }
        closeSelectionWindows()
        guard let rect else {
            state = .idle
            return
        }
        startZoom(source: rect, on: screen)
    }

    // MARK: - Zooming

    private func startZoom(source: CGRect, on screen: NSScreen) {
        let data = settings.data
        let plan = ZoomLayout.plan(screen: screen.frame, source: source,
                                   maxScale: CGFloat(data.zoomMaxScale),
                                   fullScreen: data.zoomMode == .fullScreen)
        guard plan.scale >= ZoomLayout.minUsefulScale else {
            // Nearly the whole display was chosen: there is no room to enlarge it.
            NSSound.beep()
            state = .idle
            return
        }

        generation += 1
        let thisZoom = generation

        let panel = ZoomPanel(plan: plan, edge: accent)
        panel.orderFrontRegardless()
        self.panel = panel

        if !plan.fullScreen && data.zoomShowsOutline {
            let outline = ZoomOutlineWindow(around: source, color: accent)
            outline.orderFrontRegardless()
            self.outline = outline
        }

        let capture = ZoomCapture()
        capture.onFrame = { [weak panel] surface in panel?.show(surface) }
        capture.onStop = { [weak self] in
            guard let self, self.generation == thisZoom else { return }
            self.stop()
        }
        self.capture = capture
        state = .zoomed
        onDidShowZoom?()

        // ScreenCaptureKit measures from the display's top-left corner; AppKit
        // measures from the bottom-left. Flip the y value.
        let frame = screen.frame
        let sourceRect = CGRect(x: source.minX - frame.minX, y: frame.maxY - source.maxY,
                                width: source.width, height: source.height)
        let scale = screen.backingScaleFactor
        let pixelSize = CGSize(width: plan.view.width * scale, height: plan.view.height * scale)
        let displayID = screen.displayID
        let windowNumber = panel.windowNumber

        Task { [weak self] in
            do {
                try await capture.start(displayID: displayID, sourceRect: sourceRect,
                                        pixelSize: pixelSize, excludedWindowNumber: windowNumber)
                // Closed (or replaced) while the capture was starting: let it go.
                if self?.generation != thisZoom { capture.stop() }
            } catch {
                guard let self, self.generation == thisZoom else { return }
                self.stop()
                // Most often the permission is missing, or was granted but
                // Limelight has not been reopened since. Anything else: say so
                // with a beep rather than point at the wrong setting.
                if CGPreflightScreenCaptureAccess() {
                    NSLog("Limelight: zoom capture failed to start: \(error)")
                    NSSound.beep()
                } else {
                    self.showAccessHelp()
                }
            }
        }
    }

    // MARK: - Screen Recording permission

    /// True if macOS already lets Limelight capture the screen. If not, ask
    /// macOS for it every time: that is what puts Limelight in the Screen
    /// Recording list in System Settings (and puts it back if it was removed
    /// there). macOS shows its own prompt only the first time, so on later
    /// tries also show directions to the setting.
    private func hasScreenRecordingAccess() -> Bool {
        if CGPreflightScreenCaptureAccess() { return true }
        if CGRequestScreenCaptureAccess() { return true }
        let defaults = UserDefaults.standard
        if defaults.bool(forKey: Self.askedForAccessKey) {
            showAccessHelp()
        } else {
            defaults.set(true, forKey: Self.askedForAccessKey)
        }
        return false
    }

    private func showAccessHelp() {
        let alert = NSAlert()
        alert.messageText = "Limelight needs Screen Recording access to zoom"
        alert.informativeText = """
            Zoom shows a live, enlarged copy of part of your screen. Turn on Limelight in \
            System Settings > Privacy & Security > Screen & System Audio Recording, then quit \
            and reopen Limelight.
            """
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Not Now")
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}
