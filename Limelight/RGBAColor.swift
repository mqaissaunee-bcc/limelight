//
//  RGBAColor.swift
//  Limelight
//
//  A Codable color so colors can live in the persisted Settings model and be
//  edited with a SwiftUI ColorPicker. Stored in sRGB components.
//

import AppKit
import SwiftUI

struct RGBAColor: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    init(_ nsColor: NSColor) {
        let c = nsColor.usingColorSpace(.sRGB) ?? .black
        self.init(red: Double(c.redComponent),
                  green: Double(c.greenComponent),
                  blue: Double(c.blueComponent),
                  alpha: Double(c.alphaComponent))
    }

    init(_ color: Color) {
        self.init(NSColor(color))
    }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha))
    }

    var cgColor: CGColor { nsColor.cgColor }
    var color: Color { Color(nsColor: nsColor) }
}

// Presets matching Apple's system colors (sRGB), used as defaults and by the
// toolbar palette so equality checks (for swatch selection) are exact.
extension RGBAColor {
    static let systemRed    = RGBAColor(red: 1.0,   green: 0.231, blue: 0.188)
    static let systemOrange = RGBAColor(red: 1.0,   green: 0.584, blue: 0.0)
    static let systemYellow = RGBAColor(red: 1.0,   green: 0.8,   blue: 0.0)
    static let systemGreen  = RGBAColor(red: 0.204, green: 0.780, blue: 0.349)
    static let systemBlue   = RGBAColor(red: 0.0,   green: 0.478, blue: 1.0)
}
