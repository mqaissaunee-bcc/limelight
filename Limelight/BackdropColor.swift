//
//  BackdropColor.swift
//  Limelight
//
//  The fixed set of whiteboard backdrops offered by the toolbar's board-color
//  picker. Backed by RGBAColor presets so equality checks (for the selected
//  swatch highlight) are exact.
//

import SwiftUI

enum BackdropColor: String, CaseIterable, Identifiable {
    case white, black, green

    var id: String { rawValue }

    var rgba: RGBAColor {
        switch self {
        case .white: return .boardWhite
        case .black: return .boardBlack
        case .green: return .boardGreen
        }
    }

    var color: Color { rgba.color }

    var label: String {
        switch self {
        case .white: return "Whiteboard"
        case .black: return "Blackboard"
        case .green: return "Chalkboard"
        }
    }
}
