//
//  Settings.swift
//  Limelight
//
//  The single source of truth for every tunable. Persisted to UserDefaults as a
//  Codable blob (settings only — not which modes were active). Controllers read
//  from this model so changes apply live to the running overlays.
//

import SwiftUI
import Combine

/// The persisted tunables. Defaults here are the app's factory settings.
struct SettingsData: Codable, Equatable {

    // Cursor ring
    var ringRadius: Double = 30
    var ringStrokeWidth: Double = 4
    var ringColor: RGBAColor = .systemYellow
    var ringOpacity: Double = 0.9

    // Spotlight
    var spotlightRadius: Double = 100
    var spotlightDimOpacity: Double = 0.65

    // Laser
    var laserDotSize: Double = 10
    var laserColor: RGBAColor = .systemRed
    var laserTrailDuration: Double = 0.4

    // Annotation
    var annotationColor: RGBAColor = .systemRed
    var annotationWidth: Double = 4
    var highlighterOpacity: Double = 0.35

    // Auto-fade
    var fadeHoldDelay: Double = 2.5
    var fadeDuration: Double = 1.0

    // Toolbar UI state (not a tunable, but persisted so the bar reopens where
    // and how it was left).
    /// Whether the floating toolbar is shown. Decoupled from annotation mode.
    var toolbarVisible: Bool = false
    /// Horizontal vs vertical layout.
    var toolbarOrientation: ToolbarOrientation = .horizontal
    /// Screen edge the bar is docked to; nil means floating at the saved origin.
    var toolbarDockedEdge: ToolbarEdge? = .top
    /// Saved bottom-left origin in screen coordinates (nil → default placement).
    var toolbarOriginX: Double? = nil
    var toolbarOriginY: Double? = nil

    // Whiteboard
    var whiteboardColor: RGBAColor = .boardWhite

    // Text tool (point size; S/M/L presets in the toolbar)
    var textFontSize: Double = 32

    // Math tool: render full LaTeX (KaTeX) instead of Unicode shorthand.
    var mathUsesLatex: Bool = false

    // Toolbar simplification: hide optional features to declutter the bar.
    var showWhiteboard: Bool = true
    var showTextTool: Bool = true
    var showMathTool: Bool = true

    // Zoom region
    /// A floating panel beside the selection, or the whole display.
    var zoomMode: ZoomMode = .panel
    /// The most a floating panel enlarges. A full-screen zoom fills the display.
    var zoomMaxScale: Double = 3
    /// Outline the part of the screen being zoomed.
    var zoomShowsOutline: Bool = true

    // Global hotkeys (HotKeyAction.rawValue → binding).
    var shortcuts: [String: HotKeyBinding] = HotKeyAction.defaultBindings
}

// Tolerant decoding: every field falls back to its default when absent, so
// adding a new setting never wipes a user's saved blob. (The synthesized
// memberwise initializer is preserved by keeping this in an extension.)
extension SettingsData {
    enum CodingKeys: String, CodingKey {
        case ringRadius, ringStrokeWidth, ringColor, ringOpacity
        case spotlightRadius, spotlightDimOpacity
        case laserDotSize, laserColor, laserTrailDuration
        case annotationColor, annotationWidth, highlighterOpacity
        case fadeHoldDelay, fadeDuration
        case toolbarVisible, toolbarOrientation, toolbarDockedEdge
        case toolbarOriginX, toolbarOriginY
        case whiteboardColor
        case textFontSize
        case mathUsesLatex
        case showWhiteboard, showTextTool, showMathTool
        case zoomMode, zoomMaxScale, zoomShowsOutline
        case shortcuts
    }

    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ringRadius = try c.decodeIfPresent(Double.self, forKey: .ringRadius) ?? ringRadius
        ringStrokeWidth = try c.decodeIfPresent(Double.self, forKey: .ringStrokeWidth) ?? ringStrokeWidth
        ringColor = try c.decodeIfPresent(RGBAColor.self, forKey: .ringColor) ?? ringColor
        ringOpacity = try c.decodeIfPresent(Double.self, forKey: .ringOpacity) ?? ringOpacity
        spotlightRadius = try c.decodeIfPresent(Double.self, forKey: .spotlightRadius) ?? spotlightRadius
        spotlightDimOpacity = try c.decodeIfPresent(Double.self, forKey: .spotlightDimOpacity) ?? spotlightDimOpacity
        laserDotSize = try c.decodeIfPresent(Double.self, forKey: .laserDotSize) ?? laserDotSize
        laserColor = try c.decodeIfPresent(RGBAColor.self, forKey: .laserColor) ?? laserColor
        laserTrailDuration = try c.decodeIfPresent(Double.self, forKey: .laserTrailDuration) ?? laserTrailDuration
        annotationColor = try c.decodeIfPresent(RGBAColor.self, forKey: .annotationColor) ?? annotationColor
        annotationWidth = try c.decodeIfPresent(Double.self, forKey: .annotationWidth) ?? annotationWidth
        highlighterOpacity = try c.decodeIfPresent(Double.self, forKey: .highlighterOpacity) ?? highlighterOpacity
        fadeHoldDelay = try c.decodeIfPresent(Double.self, forKey: .fadeHoldDelay) ?? fadeHoldDelay
        fadeDuration = try c.decodeIfPresent(Double.self, forKey: .fadeDuration) ?? fadeDuration
        toolbarVisible = try c.decodeIfPresent(Bool.self, forKey: .toolbarVisible) ?? toolbarVisible
        toolbarOrientation = try c.decodeIfPresent(ToolbarOrientation.self, forKey: .toolbarOrientation) ?? toolbarOrientation
        toolbarDockedEdge = try c.decodeIfPresent(ToolbarEdge.self, forKey: .toolbarDockedEdge) ?? toolbarDockedEdge
        toolbarOriginX = try c.decodeIfPresent(Double.self, forKey: .toolbarOriginX) ?? toolbarOriginX
        toolbarOriginY = try c.decodeIfPresent(Double.self, forKey: .toolbarOriginY) ?? toolbarOriginY
        whiteboardColor = try c.decodeIfPresent(RGBAColor.self, forKey: .whiteboardColor) ?? whiteboardColor
        textFontSize = try c.decodeIfPresent(Double.self, forKey: .textFontSize) ?? textFontSize
        mathUsesLatex = try c.decodeIfPresent(Bool.self, forKey: .mathUsesLatex) ?? mathUsesLatex
        showWhiteboard = try c.decodeIfPresent(Bool.self, forKey: .showWhiteboard) ?? showWhiteboard
        showTextTool = try c.decodeIfPresent(Bool.self, forKey: .showTextTool) ?? showTextTool
        showMathTool = try c.decodeIfPresent(Bool.self, forKey: .showMathTool) ?? showMathTool
        // An unknown mode (a settings file from a newer version) falls back to the default.
        zoomMode = (try? c.decodeIfPresent(ZoomMode.self, forKey: .zoomMode)) ?? zoomMode
        let storedZoomScale = try c.decodeIfPresent(Double.self, forKey: .zoomMaxScale) ?? zoomMaxScale
        zoomMaxScale = min(max(storedZoomScale, 1.5), 8)
        zoomShowsOutline = try c.decodeIfPresent(Bool.self, forKey: .zoomShowsOutline) ?? zoomShowsOutline
        var stored = try c.decodeIfPresent([String: HotKeyBinding].self, forKey: .shortcuts) ?? shortcuts
        for (key, value) in HotKeyAction.defaultBindings where stored[key] == nil { stored[key] = value }
        shortcuts = stored
    }
}

@MainActor
final class Settings: ObservableObject {

    /// Saving on every change keeps UserDefaults in sync as sliders move.
    @Published var data: SettingsData {
        didSet { persist() }
    }

    private static let key = "Limelight.SettingsData.v1"

    init() {
        if let raw = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(SettingsData.self, from: raw) {
            data = decoded
        } else {
            data = SettingsData()
        }
    }

    func resetToDefaults() {
        data = SettingsData()
    }

    private func persist() {
        guard let raw = try? JSONEncoder().encode(data) else { return }
        UserDefaults.standard.set(raw, forKey: Self.key)
    }

    /// The current display label (e.g. "⌃⌥A") for an action, for menu items and
    /// toolbar tooltips. Reflects the user's custom binding live.
    func displayLabel(_ action: HotKeyAction) -> String {
        (data.shortcuts[action.rawValue] ?? action.defaultBinding).displayLabel
    }
}
