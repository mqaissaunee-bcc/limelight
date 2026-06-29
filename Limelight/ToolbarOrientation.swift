//
//  ToolbarOrientation.swift
//  Limelight
//
//  Which way the floating toolbar lays out. Persisted in Settings and chosen
//  automatically when the bar is snapped to a screen edge (top/bottom →
//  horizontal, left/right → vertical).
//

import Foundation

enum ToolbarOrientation: String, Codable {
    case horizontal
    case vertical

    var isVertical: Bool { self == .vertical }
}
