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

    /// Perceived luminance (0…1), used to pick a legible foreground over this
    /// color (e.g. black text on yellow, white text on red).
    var luminance: Double { 0.299 * red + 0.587 * green + 0.114 * blue }

    /// True for pale colors that need dark — not white — content over them.
    var isLight: Bool { luminance > 0.6 }

    /// A copy darkened toward black, for legibility when this color is used as
    /// foreground over a light/translucent background.
    func darkened(_ amount: Double) -> Color {
        Color(.sRGB, red: red * (1 - amount), green: green * (1 - amount),
              blue: blue * (1 - amount), opacity: 1)
    }
}

// Presets matching Apple's system colors (sRGB), used as defaults and by the
// toolbar palette so equality checks (for swatch selection) are exact.
extension RGBAColor {
    static let systemRed    = RGBAColor(red: 1.0,   green: 0.231, blue: 0.188)
    static let systemOrange = RGBAColor(red: 1.0,   green: 0.584, blue: 0.0)
    static let systemYellow = RGBAColor(red: 1.0,   green: 0.8,   blue: 0.0)
    static let systemGreen  = RGBAColor(red: 0.204, green: 0.780, blue: 0.349)
    static let systemBlue   = RGBAColor(red: 0.0,   green: 0.478, blue: 1.0)
    static let systemTeal   = RGBAColor(red: 0.188, green: 0.690, blue: 0.780)
    static let systemIndigo = RGBAColor(red: 0.345, green: 0.337, blue: 0.839)
    static let white        = RGBAColor(red: 1.0,   green: 1.0,   blue: 1.0)

    // Whiteboard backdrops.
    static let boardWhite   = RGBAColor(red: 0.98,  green: 0.98,  blue: 0.98)
    static let boardBlack   = RGBAColor(red: 0.08,  green: 0.08,  blue: 0.09)
    static let boardGreen   = RGBAColor(red: 0.13,  green: 0.28,  blue: 0.22)
}
