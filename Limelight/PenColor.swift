//
//  PenColor.swift
//  Limelight
//
//  The fixed palette of stroke colors offered by the toolbar swatches. Edit the
//  cases to change which colors are available.
//

import AppKit
import SwiftUI

enum PenColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, blue

    var id: String { rawValue }

    var nsColor: NSColor {
        switch self {
        case .red:    return .systemRed
        case .orange: return .systemOrange
        case .yellow: return .systemYellow
        case .green:  return .systemGreen
        case .blue:   return .systemBlue
        }
    }

    var color: Color { Color(nsColor) }
}
