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
    /// Forwarded to the Shortcuts tab so global hotkeys pause while recording.
    var onHotKeyRecording: (Bool) -> Void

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
                ZoomPrefs(settings: settings)
                    .tabItem { Label("Zoom", systemImage: "plus.magnifyingglass") }
                ToolbarPrefs(settings: settings)
                    .tabItem { Label("Toolbar", systemImage: "slider.horizontal.3") }
                ShortcutsPrefs(settings: settings, onHotKeyRecording: onHotKeyRecording)
                    .tabItem { Label("Shortcuts", systemImage: "keyboard") }
                LaTeXHelp()
                    .tabItem { Label("LaTeX", systemImage: "function") }
            }

            Divider()
            HStack {
                Text("Limelight \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset to Defaults") { settings.resetToDefaults() }
            }
            .padding(12)
        }
        .frame(width: 580, height: 400)
    }
}

private struct ToolbarPrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            Toggle("Whiteboard", isOn: $settings.data.showWhiteboard)
            Toggle("Text tool", isOn: $settings.data.showTextTool)
            Toggle("Math tool", isOn: $settings.data.showMathTool)
            Text("Turn features off to simplify the floating toolbar. Their keyboard shortcuts and menu items keep working.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .padding()
    }
}

// MARK: - Tabs

private struct ZoomPrefs: View {
    @ObservedObject var settings: Settings
    var body: some View {
        Form {
            Picker("Show the zoom", selection: $settings.data.zoomMode) {
                Text("In a floating panel").tag(ZoomMode.panel)
                Text("Full screen").tag(ZoomMode.fullScreen)
            }
            LabeledSlider(title: "Largest panel zoom", value: $settings.data.zoomMaxScale,
                          range: 1.5...8, step: 0.5, decimals: 1)
            Toggle("Outline the area being zoomed", isOn: $settings.data.zoomShowsOutline)
            Text("Press \(settings.displayLabel(.toggleZoom)), then drag a rectangle around what to enlarge. Esc closes the zoom. The enlarged picture follows whatever scrolls under the rectangle. Changes here apply to the next zoom.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
        }
        .padding()
    }
}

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

private struct ShortcutsPrefs: View {
    @ObservedObject var settings: Settings
    var onHotKeyRecording: (Bool) -> Void
    @State private var conflict: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(HotKeyAction.allCases) { action in
                        HStack {
                            Text(action.title)
                                .frame(width: 150, alignment: .leading)
                            Spacer()
                            ShortcutRecorder(
                                binding: binding(for: action),
                                onRecordingChange: onHotKeyRecording,
                                onCommit: { commit(action, $0) }
                            )
                            .frame(width: 170, height: 22)
                        }
                    }
                }
                .padding()
            }

            if let conflict {
                Text(conflict)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
                    .padding(.bottom, 4)
            }

            HStack {
                Text("Click a shortcut, then press the keys. Include ⌃, ⌥, or ⌘. Esc cancels.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Reset Shortcuts") {
                    settings.data.shortcuts = HotKeyAction.defaultBindings
                    conflict = nil
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 10)
        }
    }

    private func binding(for action: HotKeyAction) -> Binding<HotKeyBinding> {
        Binding(
            get: { settings.data.shortcuts[action.rawValue] ?? action.defaultBinding },
            set: { settings.data.shortcuts[action.rawValue] = $0 }
        )
    }

    /// Apply a recorded binding unless it duplicates another action's shortcut.
    private func commit(_ action: HotKeyAction, _ newBinding: HotKeyBinding) {
        if let clash = HotKeyAction.allCases.first(where: { other in
            other != action &&
            (settings.data.shortcuts[other.rawValue] ?? other.defaultBinding).conflicts(with: newBinding)
        }) {
            conflict = "\(newBinding.displayLabel) is already used by \(clash.title)."
            return
        }
        conflict = nil
        settings.data.shortcuts[action.rawValue] = newBinding
    }
}

private struct LaTeXHelp: View {
    private let shorthand: [(input: String, result: String)] = [
        ("\\alpha  \\beta  \\pi", "α  β  π"),
        ("x^2", "x²"),
        ("a_1", "a₁"),
        ("\\sqrt", "√"),
        ("\\sum   \\int", "∑   ∫"),
        ("\\leq  \\geq  \\neq", "≤  ≥  ≠"),
        ("\\to   \\infty", "→   ∞"),
    ]
    private let latex: [(input: String, meaning: String)] = [
        ("\\frac{a}{b}", "fraction"),
        ("\\sqrt{x^2+y^2}", "square root"),
        ("\\int_0^\\infty e^{-x}\\,dx", "definite integral"),
        ("\\sum_{i=1}^{n} i", "summation with limits"),
        ("\\begin{matrix}a&b\\\\c&d\\end{matrix}", "a 2×2 matrix"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("The **Math tool** (fx icon) types equations. Toggle the **TeX** button to switch modes.")
                    .fixedSize(horizontal: false, vertical: true)

                section("Shorthand mode — TeX off",
                        note: "Type shorthand; it expands to Unicode on Return. Click ∑ for a symbol palette.") {
                    ForEach(shorthand, id: \.input) { row in
                        HStack {
                            Text(row.input).font(.system(.callout, design: .monospaced))
                            Spacer()
                            Text("→").foregroundStyle(.secondary)
                            Text(row.result).frame(width: 96, alignment: .leading)
                        }
                    }
                }

                section("LaTeX mode — TeX on",
                        note: "Type full LaTeX; it renders via KaTeX on Return (full fidelity).") {
                    ForEach(latex, id: \.input) { row in
                        HStack(alignment: .firstTextBaseline) {
                            Text(row.input)
                                .font(.system(.callout, design: .monospaced))
                                .textSelection(.enabled)
                            Spacer()
                            Text(row.meaning).foregroundStyle(.secondary)
                                .frame(width: 140, alignment: .leading)
                        }
                    }
                }

                Text("Equations use your pen color (white on dark boards) and the S/M/L size, and work on the whiteboard or over slides.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding()
        }
    }

    @ViewBuilder
    private func section<Content: View>(_ title: String, note: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(note).font(.caption).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            content()
        }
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
