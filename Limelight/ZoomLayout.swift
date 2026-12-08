//
//  ZoomLayout.swift
//  Limelight
//
//  Zoom Region: where the enlarged picture goes and how much it enlarges. Pure
//  geometry, in AppKit screen coordinates (points, y up). The same rules as the
//  Windows version's ZoomLayout, so both feel the same.
//

import Foundation
import CoreGraphics

/// How the zoom is shown.
enum ZoomMode: String, Codable, CaseIterable, Identifiable {
    /// A floating panel beside the selection.
    case panel
    /// The selection fills the display.
    case fullScreen

    var id: String { rawValue }
}

/// The result of laying out one zoom.
struct ZoomPlan: Equatable {
    /// The zoom window, in global screen coordinates.
    let window: CGRect
    /// The enlarged picture, inside that window (window coordinates).
    let view: CGRect
    let scale: CGFloat
    let fullScreen: Bool
}

enum ZoomLayout {
    /// Space between the selection and the panel.
    static let gap: CGFloat = 12
    /// Space between the panel and the screen edge.
    static let margin: CGFloat = 12
    /// Width of the panel's colored edge.
    static let border: CGFloat = 3
    /// A selection smaller than this on either side is a stray click.
    static let minSelection: CGFloat = 40
    /// A panel that cannot enlarge at least this much is not worth showing.
    static let minPanelScale: CGFloat = 1.5
    /// Below this even a full-screen zoom shows nothing new, so no zoom starts.
    static let minUsefulScale: CGFloat = 1.1

    /// Work out the zoom window for a selection. A floating panel goes on
    /// whichever side of the selection has the most room and never covers it;
    /// when no side has room for a useful panel, or full screen was asked for,
    /// the picture fills the screen.
    static func plan(screen: CGRect, source rawSource: CGRect,
                     maxScale: CGFloat, fullScreen: Bool) -> ZoomPlan {
        var source = rawSource.intersection(screen)
        if source.isNull || source.width < 1 || source.height < 1 {
            source = CGRect(x: screen.minX, y: screen.minY, width: 1, height: 1)
        }

        if !fullScreen {
            // Room for the picture on each side: right, below, left, above.
            let tall = screen.height - 2 * margin - 2 * border
            let wide = screen.width - 2 * margin - 2 * border
            let room: [CGSize] = [
                CGSize(width: screen.maxX - margin - (source.maxX + gap) - 2 * border, height: tall),
                CGSize(width: wide, height: source.minY - gap - (screen.minY + margin) - 2 * border),
                CGSize(width: source.minX - gap - (screen.minX + margin) - 2 * border, height: tall),
                CGSize(width: wide, height: screen.maxY - margin - (source.maxY + gap) - 2 * border),
            ]
            var best = -1
            var bestScale: CGFloat = 0
            for (index, size) in room.enumerated() {
                let scale = min(maxScale, size.width / source.width, size.height / source.height)
                if scale > bestScale + 0.001 {
                    bestScale = scale
                    best = index
                }
            }
            if best >= 0 && bestScale >= minPanelScale {
                let viewWidth = max(1, (source.width * bestScale).rounded(.down))
                let viewHeight = max(1, (source.height * bestScale).rounded(.down))
                let width = viewWidth + 2 * border
                let height = viewHeight + 2 * border
                let centeredX = (source.midX - width / 2).rounded()
                let centeredY = (source.midY - height / 2).rounded()
                var x: CGFloat
                var y: CGFloat
                switch best {
                case 0:  x = source.maxX + gap;          y = centeredY
                case 1:  x = centeredX;                  y = source.minY - gap - height
                case 2:  x = source.minX - gap - width;  y = centeredY
                default: x = centeredX;                  y = source.maxY + gap
                }
                let lowX = screen.minX + margin
                let lowY = screen.minY + margin
                x = min(max(x, lowX), max(lowX, screen.maxX - margin - width))
                y = min(max(y, lowY), max(lowY, screen.maxY - margin - height))
                return ZoomPlan(window: CGRect(x: x, y: y, width: width, height: height),
                                view: CGRect(x: border, y: border, width: viewWidth, height: viewHeight),
                                scale: bestScale, fullScreen: false)
            }
        }

        // Full screen: as large as fits, centered, with the rest left dark.
        let fill = min(screen.width / source.width, screen.height / source.height)
        let width = max(1, (source.width * fill).rounded(.down))
        let height = max(1, (source.height * fill).rounded(.down))
        return ZoomPlan(window: screen,
                        view: CGRect(x: ((screen.width - width) / 2).rounded(.down),
                                     y: ((screen.height - height) / 2).rounded(.down),
                                     width: width, height: height),
                        scale: fill, fullScreen: true)
    }
}
