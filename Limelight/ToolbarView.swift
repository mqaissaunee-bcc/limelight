//
//  ToolbarView.swift
//  Limelight
//
//  The contents of the floating control bar. Every control routes to the same
//  OverlayController methods the hotkeys and menu use — a single source of
//  truth — and reflects the controller's published state live.
//
//  Two zones:
//   • An always-visible row of mode toggles (Annotation, Ring, Spotlight, Laser)
//     plus the close button and drag handle.
//   • An annotation section (tools, swatches, auto-fade, undo, clear) revealed
//     only while annotation mode is on, so the bar shrinks when it's off.
//
//  Lays out horizontally or vertically depending on the docked orientation.
//

import SwiftUI

struct ToolbarView: View {

    @ObservedObject var controller: OverlayController
    @ObservedObject var settings: Settings

    /// Reports drag-handle movement to the panel: (cumulative translation, ended).
    var onDrag: (CGSize, Bool) -> Void
    /// Tells the panel the user is interacting (drag/popover) so it won't fade.
    var setInteracting: (Bool) -> Void
    /// Reports the hovered control's hint (label + shortcut) to the panel, which
    /// shows it in a custom tooltip that can sit above the floating bar.
    var setHint: (String?) -> Void

    @State private var showShapes = false
    @State private var showRingColors = false
    @State private var showLaserColors = false
    @State private var showBackdrops = false
    @State private var showSymbols = false
    /// Drives the hover-reveal of the close button and proximity polish.
    @State private var isHovering = false
    /// The hint text for whichever control the cursor is currently over.
    @State private var hoveredHint: String?

    private var orientation: ToolbarOrientation { settings.data.toolbarOrientation }

    /// "Limelight" brand accents: a soft warm tint for the bar and a readable
    /// amber for its edge and drag handle, so the toolbar has identity instead
    /// of blending into the desktop.
    private let limelight = Color(red: 1.0, green: 0.80, blue: 0.30)
    private let limelightInk = Color(red: 0.92, green: 0.56, blue: 0.06)

    var body: some View {
        AdaptiveStack(orientation: orientation, spacing: 6) {
            // Close button reveals on hover and is separated from the drag
            // handle by a divider, so it can't be hit while grabbing the handle.
            closeButton
                .opacity(isHovering ? 1 : 0)
                .allowsHitTesting(isHovering)
            divider
                .opacity(isHovering ? 1 : 0)
            dragHandle
            divider

            // Always-visible mode toggles, each tinted with its feature color.
            toggle("square.and.pencil", isOn: controller.isAnnotating,
                   help: "Annotation", shortcut: settings.displayLabel(.toggleAnnotation),
                   tint: settings.data.annotationColor) {
                controller.toggleAnnotation()
            }
            toggle("smallcircle.filled.circle", isOn: controller.isRingVisible,
                   help: "Cursor ring", shortcut: settings.displayLabel(.toggleRing),
                   tint: settings.data.ringColor) {
                controller.toggleRing()
            }
            // Ring color — revealed only while the ring is on.
            if controller.isRingVisible {
                colorControl(color: $settings.data.ringColor,
                             isPresented: $showRingColors, help: "Ring color")
            }
            toggle("flashlight.on.fill", isOn: controller.isSpotlightOn,
                   help: "Spotlight", shortcut: settings.displayLabel(.toggleSpotlight),
                   tint: .systemTeal) {
                controller.toggleSpotlight()
            }
            toggle("rays", isOn: controller.isLaserOn,
                   help: "Laser", shortcut: settings.displayLabel(.toggleLaser),
                   tint: settings.data.laserColor) {
                controller.toggleLaser()
            }
            // Laser color — revealed only while the laser is on.
            if controller.isLaserOn {
                colorControl(color: $settings.data.laserColor,
                             isPresented: $showLaserColors, help: "Laser color")
            }
            toggle("plus.magnifyingglass", isOn: controller.isZoomOn,
                   help: "Zoom region", shortcut: settings.displayLabel(.toggleZoom),
                   tint: .systemBlue) {
                controller.toggleZoom()
            }
            // Whiteboard toggle + its board/image controls (hideable in Prefs).
            if settings.data.showWhiteboard {
                toggle("rectangle.fill", isOn: controller.isWhiteboardOn,
                       help: "Whiteboard", shortcut: settings.displayLabel(.toggleWhiteboard),
                       tint: .systemIndigo) {
                    controller.toggleWhiteboard()
                }
                // Board color + image controls — revealed only while on.
                if controller.isWhiteboardOn {
                    backdropControl
                    iconAction("photo", hint: "Import image (⌘V to paste)") {
                        controller.importBoardImageFromFile()
                    }
                    if controller.hasBoardImage {
                        iconAction("xmark.circle", hint: "Remove image") {
                            controller.setBoardImage(nil)
                        }
                    }
                }
            }

            // Annotation section — revealed whenever drawing is active.
            if controller.isDrawingActive {
                divider
                toolButton(.pen)
                toolButton(.highlighter)
                if settings.data.showTextTool { toolButton(.text) }
                if settings.data.showMathTool { toolButton(.math) }
                shapesButton
                // Text size — revealed while a text/math tool is active.
                if controller.activeTool.usesTextEntry {
                    fontSizeControl
                }
                // LaTeX toggle + symbol palette — revealed for the math tool.
                if controller.activeTool.isMath {
                    latexToggle
                    mathPaletteButton
                }
                divider
                swatches
                divider
                toggle("timer", isOn: controller.isAutoFade,
                       help: "Auto-fade ink", shortcut: settings.displayLabel(.toggleAutoFade)) {
                    controller.toggleAutoFade()
                }
                action("arrow.uturn.backward", help: "Undo", shortcut: settings.displayLabel(.undo)) {
                    controller.undo()
                }
                action("trash", help: "Clear", shortcut: settings.displayLabel(.clear)) {
                    controller.clear()
                }
                divider
                iconAction("doc.on.doc", hint: "Copy board to clipboard") {
                    controller.copyBoardToClipboard()
                }
                iconAction("square.and.arrow.down", hint: "Save board as PNG") {
                    controller.saveBoardToFile()
                }
            }
        }
        .padding(.horizontal, orientation.isVertical ? 6 : 10)
        .padding(.vertical, orientation.isVertical ? 10 : 6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(limelight.opacity(0.14))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(limelightInk.opacity(0.55), lineWidth: 1)
                )
        )
        .fixedSize()
        .animation(.easeInOut(duration: 0.15), value: controller.isAnnotating)
        .animation(.easeInOut(duration: 0.15), value: isHovering)
        .onHover { hovering in
            isHovering = hovering
            if !hovering { hoveredHint = nil }
        }
        .onChange(of: hoveredHint) { setHint($0) }
    }

    // MARK: - Close & drag

    private var closeButton: some View {
        Button {
            controller.hideToolbar()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 20, height: 20)
                .foregroundStyle(.secondary)
                .background(Circle().fill(Color.primary.opacity(0.08)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint("Hide toolbar (\(settings.displayLabel(.toggleToolbar)))", current: $hoveredHint)
    }

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(limelightInk)
            .frame(width: orientation.isVertical ? 28 : 22,
                   height: orientation.isVertical ? 22 : 28)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { onDrag($0.translation, false) }
                    .onEnded { onDrag($0.translation, true) }
            )
            .hint("Drag to move · snaps to screen edges", current: $hoveredHint)
    }

    // MARK: - Tools

    private func toolButton(_ tool: DrawingTool) -> some View {
        let isOn = controller.activeTool == tool
        return Button {
            controller.setTool(tool)
        } label: {
            iconLabel(tool.symbolName, isOn: isOn)
        }
        .buttonStyle(.plain)
        .hint("\(tool.label) (\(settings.displayLabel(.cycleTool)) cycles tools)", current: $hoveredHint)
    }

    /// Folds the four shape tools behind one button + popover. Shows the active
    /// shape's icon (and reads as "on") whenever a shape tool is selected.
    private var shapesButton: some View {
        let activeShape = controller.activeTool.isShape ? controller.activeTool : nil
        return Button {
            showShapes.toggle()
        } label: {
            iconLabel(activeShape?.symbolName ?? "square.on.circle",
                      isOn: activeShape != nil)
        }
        .buttonStyle(.plain)
        .hint("Shapes (\(settings.displayLabel(.cycleTool)) cycles tools)", current: $hoveredHint)
        .onChange(of: showShapes) { open in setInteracting(open) }
        .popover(isPresented: $showShapes, arrowEdge: orientation.isVertical ? .leading : .top) {
            shapesPopover
        }
    }

    private var shapesPopover: some View {
        HStack(spacing: 6) {
            ForEach(DrawingTool.shapes) { shape in
                let isOn = controller.activeTool == shape
                Button {
                    controller.setTool(shape)
                    showShapes = false
                } label: {
                    iconLabel(shape.symbolName, isOn: isOn)
                }
                .buttonStyle(.plain)
                .help(shape.label)
            }
        }
        .padding(8)
    }

    // MARK: - Swatches

    private var swatches: some View {
        AdaptiveStack(orientation: orientation, spacing: 6) {
            ForEach(PenColor.allCases) { pen in
                Button {
                    settings.data.annotationColor = pen.rgba
                } label: {
                    Circle()
                        .fill(pen.color)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                        .overlay(
                            Circle().strokeBorder(
                                Color.primary,
                                lineWidth: settings.data.annotationColor == pen.rgba ? 2 : 0
                            )
                        )
                }
                .buttonStyle(.plain)
                .hint("\(pen.rawValue.capitalized) pen", current: $hoveredHint)
            }
        }
    }

    // MARK: - Ring / laser color (contextual)

    /// A color dot that opens a palette popover, shown next to a mode toggle
    /// only while that mode is on.
    private func colorControl(color: Binding<RGBAColor>,
                              isPresented: Binding<Bool>,
                              help: String) -> some View {
        Button {
            isPresented.wrappedValue.toggle()
        } label: {
            Circle()
                .fill(color.wrappedValue.color)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1))
                .frame(width: 22, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint("\(help) (click to pick)", current: $hoveredHint)
        .onChange(of: isPresented.wrappedValue) { open in setInteracting(open) }
        .popover(isPresented: isPresented, arrowEdge: orientation.isVertical ? .leading : .top) {
            colorPalette(selected: color, isPresented: isPresented)
        }
    }

    /// Toggles the math tool between Unicode shorthand and full LaTeX (KaTeX).
    private var latexToggle: some View {
        Button {
            settings.data.mathUsesLatex.toggle()
        } label: {
            Text("TeX")
                .font(.system(size: 11, weight: .bold))
                .frame(width: 30, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(settings.data.mathUsesLatex ? Color.accentColor : Color.clear)
                )
                .foregroundStyle(settings.data.mathUsesLatex ? Color.white : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint(settings.data.mathUsesLatex ? "LaTeX rendering: on" : "LaTeX rendering: off",
              current: $hoveredHint)
    }

    /// Opens the math symbol palette; inserts into the active math entry.
    private var mathPaletteButton: some View {
        Button {
            showSymbols.toggle()
        } label: {
            Text("∑")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(showSymbols ? Color.accentColor : Color.clear)
                )
                .foregroundStyle(showSymbols ? Color.white : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint("Insert symbol", current: $hoveredHint)
        .onChange(of: showSymbols) { open in setInteracting(open) }
        .popover(isPresented: $showSymbols, arrowEdge: orientation.isVertical ? .leading : .top) {
            MathPaletteView { controller.insertMathSymbol($0) }
        }
    }

    /// Text-size presets (S / M / L), shown while the text tool is active.
    private static let textSizes: [(label: String, name: String, size: Double)] = [
        ("S", "Small", 20), ("M", "Medium", 32), ("L", "Large", 48)
    ]

    private var fontSizeControl: some View {
        AdaptiveStack(orientation: orientation, spacing: 2) {
            ForEach(Self.textSizes, id: \.label) { preset in
                let isOn = settings.data.textFontSize == preset.size
                Button {
                    settings.data.textFontSize = preset.size
                } label: {
                    Text(preset.label)
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 22, height: 28)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isOn ? Color.accentColor : Color.clear)
                        )
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hint("\(preset.name) text", current: $hoveredHint)
            }
        }
    }

    /// The whiteboard backdrop picker (White / Black / Green), shown next to the
    /// Whiteboard toggle while it's on.
    private var backdropControl: some View {
        Button {
            showBackdrops.toggle()
        } label: {
            Circle()
                .fill(settings.data.whiteboardColor.color)
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(.gray.opacity(0.6), lineWidth: 1))
                .frame(width: 22, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint("Board color (click to pick)", current: $hoveredHint)
        .onChange(of: showBackdrops) { open in setInteracting(open) }
        .popover(isPresented: $showBackdrops, arrowEdge: orientation.isVertical ? .leading : .top) {
            HStack(spacing: 6) {
                ForEach(BackdropColor.allCases) { backdrop in
                    Button {
                        controller.setWhiteboardColor(backdrop.rgba)
                        showBackdrops = false
                    } label: {
                        Circle()
                            .fill(backdrop.color)
                            .frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(.gray.opacity(0.5), lineWidth: 1))
                            .overlay(
                                Circle().strokeBorder(
                                    Color.accentColor,
                                    lineWidth: settings.data.whiteboardColor == backdrop.rgba ? 2 : 0
                                )
                            )
                    }
                    .buttonStyle(.plain)
                    .help(backdrop.label)
                }
            }
            .padding(8)
        }
    }

    private func colorPalette(selected: Binding<RGBAColor>,
                              isPresented: Binding<Bool>) -> some View {
        HStack(spacing: 6) {
            ForEach(PenColor.allCases) { pen in
                Button {
                    selected.wrappedValue = pen.rgba
                    isPresented.wrappedValue = false
                } label: {
                    Circle()
                        .fill(pen.color)
                        .frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                        .overlay(
                            Circle().strokeBorder(
                                Color.primary,
                                lineWidth: selected.wrappedValue == pen.rgba ? 2 : 0
                            )
                        )
                }
                .buttonStyle(.plain)
                .help(pen.rawValue.capitalized)
            }
        }
        .padding(8)
    }

    // MARK: - Building blocks

    private var divider: some View {
        Group {
            if orientation.isVertical {
                Rectangle().fill(Color.primary.opacity(0.15)).frame(width: 22, height: 1)
            } else {
                Rectangle().fill(Color.primary.opacity(0.15)).frame(width: 1, height: 22)
            }
        }
    }

    /// A strong filled/tinted state makes an active toggle obvious at a glance.
    private func iconLabel(_ systemImage: String, isOn: Bool,
                           fill: Color = .accentColor,
                           onForeground: Color = .white,
                           offForeground: Color = .primary) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 14, weight: isOn ? .bold : .medium))
            .frame(width: 28, height: 28)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isOn ? fill : Color.clear)
            )
            .foregroundStyle(isOn ? onForeground : offForeground)
            .contentShape(Rectangle())
    }

    private func toggle(_ systemImage: String, isOn: Bool, help: String,
                        shortcut: String,
                        tint: RGBAColor? = nil,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if let tint {
                // Colored at rest (darkened if pale, so it stays readable on the
                // light material), filled with a legible foreground when on.
                iconLabel(systemImage, isOn: isOn,
                          fill: tint.color,
                          onForeground: tint.isLight ? .black : .white,
                          offForeground: tint.isLight ? tint.darkened(0.4) : tint.color)
            } else {
                iconLabel(systemImage, isOn: isOn)
            }
        }
        .buttonStyle(.plain)
        .hint("\(help) (\(shortcut))", current: $hoveredHint)
    }

    private func action(_ systemImage: String, help: String,
                        shortcut: String,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 28)
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint("\(help) (\(shortcut))", current: $hoveredHint)
    }

    /// A plain icon button with a custom tooltip and no keyboard shortcut.
    private func iconAction(_ systemImage: String, hint: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 28)
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hint(hint, current: $hoveredHint)
    }
}

private extension View {
    /// Reports this control's hint text to `current` while hovered, clearing it
    /// on exit (only if still the active hint, to avoid flicker when moving
    /// directly between adjacent controls).
    func hint(_ text: String, current: Binding<String?>) -> some View {
        onHover { inside in
            if inside {
                current.wrappedValue = text
            } else if current.wrappedValue == text {
                current.wrappedValue = nil
            }
        }
    }
}
