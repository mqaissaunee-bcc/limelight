//
//  ToolbarPanel.swift
//  Limelight
//
//  A small floating control bar. It's a non-activating NSPanel so clicking its
//  buttons never steals focus from the slides underneath, and it sits ABOVE the
//  annotation overlay so the capturing overlay can't intercept its buttons.
//
//  The panel owns all geometry: it sizes itself to the SwiftUI content (which
//  grows/shrinks as the annotation section is revealed) and snaps to the nearest
//  screen edge when dragged near one. Position, orientation, and dock state are
//  persisted through Settings so the bar reopens where it was left.
//

import AppKit
import SwiftUI
import Combine

@MainActor
final class ToolbarPanel: NSPanel {

    private let controller: OverlayController
    private let settings: Settings

    /// Offset from the cursor to the frame origin, captured at drag start. We
    /// track the global cursor rather than the gesture's translation: moving the
    /// window shifts the gesture's own coordinate space under the cursor, which
    /// feeds back into the translation and makes the drag lag/jitter.
    private var dragMouseOffset: CGSize?

    /// Distance (pt) from an edge within which the bar snaps to it.
    private let snapDistance: CGFloat = 28
    /// Gap (pt) kept between a docked bar and the screen edge.
    private let dockMargin: CGFloat = 8

    private var cancellables: Set<AnyCancellable> = []

    /// Custom tooltip that can sit above this high-level panel (AppKit's built-in
    /// tooltips render below it).
    private let tooltip = TooltipPanel()

    init(controller: OverlayController, settings: Settings) {
        self.controller = controller
        self.settings = settings

        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 44),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false

        // One level above the overlay (.screenSaver) so buttons stay clickable
        // even while the overlay is capturing the mouse.
        level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        ignoresMouseEvents = false

        let root = ToolbarView(
            controller: controller,
            settings: settings,
            onDrag: { [weak self] translation, ended in
                self?.handleDrag(translation: translation, ended: ended)
            },
            setInteracting: { [weak self] active in
                self?.setInteracting(active)
            },
            setHint: { [weak self] text in
                self?.updateTooltip(text)
            }
        )
        let host = NSHostingController(rootView: root)
        contentViewController = host

        // Re-fit and re-dock whenever the bar grows or shrinks: the annotation
        // section appearing, or the ring/laser color control being revealed.
        for change in [controller.$isAnnotating, controller.$isRingVisible,
                       controller.$isLaserOn, controller.$isWhiteboardOn,
                       controller.$hasBoardImage] {
            change
                .removeDuplicates()
                .sink { [weak self] _ in self?.scheduleRelayout() }
                .store(in: &cancellables)
        }
        // The size control and symbol palette appear/disappear with the tool.
        controller.$activeTool
            .removeDuplicates()
            .sink { [weak self] _ in self?.scheduleRelayout() }
            .store(in: &cancellables)
        // Toolbar-simplification toggles (Preferences) add/remove controls.
        settings.$data
            .map { ($0.showWhiteboard ? 1 : 0) | ($0.showTextTool ? 2 : 0) | ($0.showMathTool ? 4 : 0) }
            .removeDuplicates()
            .sink { [weak self] _ in self?.scheduleRelayout() }
            .store(in: &cancellables)
    }

    // Non-activating: never become key/main so focus stays with the slides.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    // MARK: - Show / hide

    /// Size to content, position from saved state, and reveal.
    func present() {
        relayout()
        orderFrontRegardless()
    }

    func dismiss() {
        tooltip.hide()
        orderOut(nil)
    }

    // MARK: - Tooltip

    private func updateTooltip(_ text: String?) {
        guard isVisible, let text, !text.isEmpty else {
            tooltip.hide()
            return
        }
        tooltip.show(text: text,
                     toolbarFrame: frame,
                     orientation: settings.data.toolbarOrientation,
                     edge: settings.data.toolbarDockedEdge,
                     aboveLevel: level)
    }

    // MARK: - Dragging & snapping

    private func handleDrag(translation: CGSize, ended: Bool) {
        let mouse = NSEvent.mouseLocation
        if dragMouseOffset == nil {
            dragMouseOffset = CGSize(width: mouse.x - frame.origin.x,
                                     height: mouse.y - frame.origin.y)
            setInteracting(true)
        }
        guard let offset = dragMouseOffset else { return }
        // Lock the frame to the cursor in global screen coordinates.
        setFrameOrigin(NSPoint(x: mouse.x - offset.width,
                               y: mouse.y - offset.height))
        if ended {
            dragMouseOffset = nil
            snapToNearestEdge()
            persistGeometry()
            setInteracting(false)
        }
    }

    /// Snap to the closest screen edge if within `snapDistance`; otherwise leave
    /// the bar floating. Docking to a side edge also flips the orientation.
    private func snapToNearestEdge() {
        let area = currentScreen().visibleFrame
        let f = frame
        let dTop = area.maxY - f.maxY
        let dBottom = f.minY - area.minY
        let dLeft = f.minX - area.minX
        let dRight = area.maxX - f.maxX
        let nearest = min(dTop, dBottom, dLeft, dRight)

        guard nearest <= snapDistance else {
            settings.data.toolbarDockedEdge = nil
            return
        }

        let edge: ToolbarEdge
        if nearest == dTop { edge = .top }
        else if nearest == dBottom { edge = .bottom }
        else if nearest == dLeft { edge = .left }
        else { edge = .right }

        settings.data.toolbarDockedEdge = edge
        // Changing orientation re-flows the SwiftUI body; relayout once it has.
        if settings.data.toolbarOrientation != edge.orientation {
            settings.data.toolbarOrientation = edge.orientation
        }
        scheduleRelayout()
    }

    // MARK: - Layout

    /// SwiftUI updates `fittingSize` after its render pass, so defer relayout to
    /// the next runloop tick to pick up size changes from orientation/section
    /// toggles.
    private func scheduleRelayout() {
        DispatchQueue.main.async { [weak self] in self?.relayout() }
    }

    /// Size to the current SwiftUI content, then position by dock state.
    private func relayout() {
        guard let host = contentViewController else { return }
        host.view.layoutSubtreeIfNeeded()
        setContentSize(host.view.fittingSize)
        repositionForCurrentSize()
    }

    /// Place the (freshly sized) bar against its docked edge, or at the saved
    /// floating origin, clamped to the screen.
    private func repositionForCurrentSize() {
        let area = currentScreen().visibleFrame
        let size = frame.size
        let savedX = settings.data.toolbarOriginX.map { CGFloat($0) }
        let savedY = settings.data.toolbarOriginY.map { CGFloat($0) }

        func clampX(_ x: CGFloat) -> CGFloat {
            min(max(x, area.minX), area.maxX - size.width)
        }
        func clampY(_ y: CGFloat) -> CGFloat {
            min(max(y, area.minY), area.maxY - size.height)
        }

        let origin: NSPoint
        switch settings.data.toolbarDockedEdge {
        case .top:
            origin = NSPoint(x: clampX(savedX ?? area.midX - size.width / 2),
                             y: area.maxY - size.height - dockMargin)
        case .bottom:
            origin = NSPoint(x: clampX(savedX ?? area.midX - size.width / 2),
                             y: area.minY + dockMargin)
        case .left:
            origin = NSPoint(x: area.minX + dockMargin,
                             y: clampY(savedY ?? area.midY - size.height / 2))
        case .right:
            origin = NSPoint(x: area.maxX - size.width - dockMargin,
                             y: clampY(savedY ?? area.midY - size.height / 2))
        case nil:
            origin = NSPoint(x: clampX(savedX ?? area.midX - size.width / 2),
                             y: clampY(savedY ?? area.maxY - size.height - dockMargin))
        }
        setFrameOrigin(origin)
    }

    private func persistGeometry() {
        settings.data.toolbarOriginX = Double(frame.origin.x)
        settings.data.toolbarOriginY = Double(frame.origin.y)
    }

    /// The screen the bar currently sits on (by its center), falling back to the
    /// main screen.
    private func currentScreen() -> NSScreen {
        let center = NSPoint(x: frame.midX, y: frame.midY)
        return NSScreen.screens.first(where: { NSMouseInRect(center, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first!
    }

    // MARK: - Interaction

    /// Hide the tooltip while the user is dragging the bar or has a popover open
    /// (the bar itself stays fully opaque at all times).
    private func setInteracting(_ active: Bool) {
        if active { tooltip.hide() }
    }
}
