//
//  ToolbarEdge.swift
//  Limelight
//
//  The screen edge the toolbar is docked to, if any. Drives snapping and the
//  orientation that pairs with each edge. `nil` (not represented here) means the
//  bar is floating freely at a saved origin.
//

import Foundation

enum ToolbarEdge: String, Codable {
    case top
    case bottom
    case left
    case right

    /// Edges run horizontal toolbars along the top/bottom and vertical ones up
    /// the sides.
    var orientation: ToolbarOrientation {
        switch self {
        case .top, .bottom: return .horizontal
        case .left, .right: return .vertical
        }
    }
}
