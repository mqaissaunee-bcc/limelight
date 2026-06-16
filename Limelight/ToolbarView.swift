//
//  ToolbarView.swift
//  Limelight
//
//  The contents of the floating control bar. Every control routes to the same
//  OverlayController methods the hotkeys and menu use — a single source of
//  truth — and reflects the controller's published state live.
//

import SwiftUI

struct ToolbarView: View {

    @ObservedObject var controller: OverlayController
    @ObservedObject var settings: Settings

    /// Reports drag-handle movement to the panel: (cumulative translation, ended).
    var onDrag: (CGSize, Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            dragHandle
            divider

            // Annotation toggle — the click-to-exit control.
            toggle(systemImage: "square.and.pencil", isOn: controller.isAnnotating) {
                controller.toggleAnnotation()
            }
            // Auto-fade ink toggle.
            toggle(systemImage: "timer", isOn: controller.isAutoFade) {
                controller.toggleAutoFade()
            }
            divider

            // Drawing tools — the active one is highlighted; ⌃⌥T cycles them.
            ForEach(DrawingTool.allCases) { toolButton($0) }
            divider

            // Cursor ring toggle.
            toggle(systemImage: "smallcircle.filled.circle", isOn: controller.isRingVisible) {
                controller.toggleRing()
            }
            // Ring color (independent of pen ink) — click to cycle the palette.
            ringColorButton
            // Spotlight / dim toggle.
            toggle(systemImage: "flashlight.on.fill", isOn: controller.isSpotlightOn) {
                controller.toggleSpotlight()
            }
            // Laser pointer toggle.
            toggle(systemImage: "rays", isOn: controller.isLaserOn) {
                controller.toggleLaser()
            }
            // Laser color (independent of ring and pen ink) — click to cycle.
            laserColorButton
            divider

            action(systemImage: "arrow.uturn.backward") { controller.undo() }
            action(systemImage: "trash") { controller.clear() }
            divider

            swatches
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(.white.opacity(0.15))
                )
        )
        .fixedSize()
    }

    // MARK: - Pieces

    private var dragHandle: some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 28)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { onDrag($0.translation, false) }
                    .onEnded { onDrag($0.translation, true) }
            )
    }

    private var swatches: some View {
        HStack(spacing: 6) {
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
                .help("Set pen color")
            }
        }
    }

    private var ringColorButton: some View {
        Button {
            settings.data.ringColor = nextPaletteColor(after: settings.data.ringColor)
        } label: {
            Image(systemName: "circle")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(settings.data.ringColor.color)
                .frame(width: 26, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Ring color (click to cycle)")
    }

    private var laserColorButton: some View {
        Button {
            settings.data.laserColor = nextPaletteColor(after: settings.data.laserColor)
        } label: {
            Image(systemName: "circle.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(settings.data.laserColor.color)
                .frame(width: 26, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Laser color (click to cycle)")
    }

    /// Advance to the next palette color; if the current color isn't in the
    /// palette (e.g. set via the Preferences ColorPicker), start at the first.
    private func nextPaletteColor(after current: RGBAColor) -> RGBAColor {
        let all = PenColor.allCases
        if let index = all.firstIndex(where: { $0.rgba == current }) {
            return all[(index + 1) % all.count].rgba
        }
        return all[0].rgba
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.15))
            .frame(width: 1, height: 22)
    }

    private func toolButton(_ drawingTool: DrawingTool) -> some View {
        let isOn = controller.activeTool == drawingTool
        return Button {
            controller.setTool(drawingTool)
        } label: {
            Image(systemName: drawingTool.symbolName)
                .font(.system(size: 14, weight: .medium))
                .frame(width: 28, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOn ? Color.accentColor : Color.clear)
                )
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(drawingTool.label)
    }

    private func toggle(systemImage: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 28)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isOn ? Color.accentColor : Color.clear)
                )
                .foregroundStyle(isOn ? Color.white : Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func action(systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 28)
                .foregroundStyle(Color.primary)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
