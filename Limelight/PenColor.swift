//
//  PenColor.swift
//  Limelight
//
//  The fixed palette of quick-pick colors offered by the toolbar swatches and
//  the ring/laser color cycle buttons. Backed by RGBAColor presets so the values
//  match the Settings model exactly (for swatch-selection highlighting).
//

import SwiftUI

enum PenColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, blue

    var id: String { rawValue }

    var rgba: RGBAColor {
        switch self {
        case .red:    return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green:  return .systemGreen
        case .blue:   return .systemBlue
        }
    }

    var color: Color { rgba.color }
}
