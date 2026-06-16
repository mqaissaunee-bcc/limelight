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
}
