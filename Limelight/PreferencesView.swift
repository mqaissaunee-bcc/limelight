//
//  PreferencesView.swift
//  Limelight
//
//  The Preferences window UI: a tab per feature, each binding directly to the
//  shared Settings model so edits apply live and persist.
//

import SwiftUI

struct PreferencesView: View {

    @ObservedObject var settings: Settings

    var body: some View {
        VStack(spacing: 0) {
            TabView {
                RingPrefs(settings: settings)
                    .tabItem { Label("Ring", systemImage: "smallcircle.filled.circle") }
                SpotlightPrefs(settings: settings)
                    .tabItem { Label("Spotlight", systemImage: "flashlight.on.fill") }
                LaserPrefs(settings: settings)
                    .tabItem { Label("Laser", systemImage: "rays") }
                AnnotationPrefs(settings: settings)
                    .tabItem { Label("Annotation", systemImage: "highlighter") }
                FadePrefs(settings: settings)
                    .tabItem { Label("Fade", systemImage: "timer") }
            }

            Divider()
            HStack {
                Spacer()
                Button("Reset to Defaults") { settings.resetToDefaults() }
            }
            .padding(12)
        }
        .frame(width: 460, height: 380)
    }
}

// MARK: - Tabs

private struct RingPrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            LabeledSlider(title: "Radius", value: $settings.data.ringRadius, range: 10...150)
            Stepper("Stroke width: \(Int(settings.data.ringStrokeWidth)) pt",
                    value: $settings.data.ringStrokeWidth, in: 1...20, step: 1)
            LabeledSlider(title: "Opacity", value: $settings.data.ringOpacity,
                          range: 0.1...1, step: 0.05, decimals: 2)
            ColorPicker("Color", selection: rgbaBinding($settings.data.ringColor))
        }
        .padding()
    }
}

private struct SpotlightPrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            LabeledSlider(title: "Spotlight radius", value: $settings.data.spotlightRadius, range: 30...400)
            LabeledSlider(title: "Dim opacity", value: $settings.data.spotlightDimOpacity,
                          range: 0.1...0.95, step: 0.05, decimals: 2)
        }
        .padding()
    }
}

private struct LaserPrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            Stepper("Dot size: \(Int(settings.data.laserDotSize)) pt",
                    value: $settings.data.laserDotSize, in: 4...40, step: 1)
            LabeledSlider(title: "Trail duration", value: $settings.data.laserTrailDuration,
                          range: 0.1...2.0, step: 0.05, decimals: 2)
            ColorPicker("Color", selection: rgbaBinding($settings.data.laserColor))
        }
        .padding()
    }
}

private struct AnnotationPrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            ColorPicker("Default color", selection: rgbaBinding($settings.data.annotationColor))
            Stepper("Default width: \(Int(settings.data.annotationWidth)) pt",
                    value: $settings.data.annotationWidth, in: 1...30, step: 1)
            LabeledSlider(title: "Highlighter opacity", value: $settings.data.highlighterOpacity,
                          range: 0.05...1, step: 0.05, decimals: 2)
        }
        .padding()
    }
}

private struct FadePrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            LabeledSlider(title: "Hold delay", value: $settings.data.fadeHoldDelay,
                          range: 0.5...10, step: 0.5, decimals: 1)
            LabeledSlider(title: "Fade duration", value: $settings.data.fadeDuration,
                          range: 0.2...5, step: 0.1, decimals: 1)
        }
        .padding()
    }
}

// MARK: - Reusable controls

private struct LabeledSlider: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var step: Double = 1
    var decimals: Int = 0

    var body: some View {
        HStack {
            Text(title).frame(width: 130, alignment: .leading)
            Slider(value: $value, in: range, step: step)
            Text(String(format: "%.\(decimals)f", value))
                .monospacedDigit()
                .frame(width: 46, alignment: .trailing)
        }
    }
}

/// Bridges a Binding<RGBAColor> to the Binding<Color> a ColorPicker needs.
private func rgbaBinding(_ source: Binding<RGBAColor>) -> Binding<Color> {
    Binding(
        get: { source.wrappedValue.color },
        set: { source.wrappedValue = RGBAColor($0) }
    )
}
