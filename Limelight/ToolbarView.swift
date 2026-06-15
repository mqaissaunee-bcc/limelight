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

    /// Reports drag-handle movement to the panel: (cumulative translation, ended).
    var onDrag: (CGSize, Bool) -> Void

    var body: some View {
        HStack(spacing: 8) {
            dragHandle
            divider

            // Annotation toggle — the click-to-exit control.
            toggle(systemImage: "highlighter", isOn: controller.isAnnotating) {
                controller.toggleAnnotation()
            }
            // Cursor ring toggle.
            toggle(systemImage: "smallcircle.filled.circle", isOn: controller.isRingVisible) {
                controller.toggleRing()
            }
            // Spotlight / dim toggle.
            toggle(systemImage: "flashlight.on.fill", isOn: controller.isSpotlightOn) {
                controller.toggleSpotlight()
            }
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
                    controller.setColor(pen)
                } label: {
                    Circle()
                        .fill(pen.color)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 0.5))
                        .overlay(
                            Circle().strokeBorder(
                                Color.primary,
                                lineWidth: controller.activeColor == pen ? 2 : 0
                            )
                        )
                }
                .buttonStyle(.plain)
                .help("Set pen color")
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.15))
            .frame(width: 1, height: 22)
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
