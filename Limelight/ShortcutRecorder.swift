//
//  ShortcutRecorder.swift
//  Limelight
//
//  A SwiftUI control for recording a global hotkey. SwiftUI has no native
//  shortcut recorder, so this wraps an NSButton that becomes first responder and
//  captures the next key-down. While recording, the caller suspends the global
//  hotkeys (via onRecordingChange) so the pressed combo reaches this view rather
//  than firing its command.
//

import SwiftUI
import Carbon

struct ShortcutRecorder: NSViewRepresentable {
    /// The current binding (read for display; writes go through onCommit so the
    /// parent can reject conflicts).
    @Binding var binding: HotKeyBinding
    /// Called when recording starts (true) and ends (false).
    var onRecordingChange: (Bool) -> Void
    /// Proposes a newly recorded binding; the parent validates and applies it.
    var onCommit: (HotKeyBinding) -> Void

    func makeNSView(context: Context) -> RecorderButton {
        let button = RecorderButton()
        button.onRecordingChange = onRecordingChange
        button.onCommit = onCommit
        button.refresh(binding)
        return button
    }

    func updateNSView(_ button: RecorderButton, context: Context) {
        button.onRecordingChange = onRecordingChange
        button.onCommit = onCommit
        if !button.isRecording { button.refresh(binding) }
    }
}

final class RecorderButton: NSButton {

    var onRecordingChange: ((Bool) -> Void)?
    var onCommit: ((HotKeyBinding) -> Void)?
    private(set) var isRecording = false
    private var current = HotKeyBinding(keyCode: 0, modifiers: 0, keyLabel: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        bezelStyle = .rounded
        setButtonType(.momentaryPushIn)
        font = .systemFont(ofSize: 12)
        alignment = .center
        target = self
        action = #selector(toggleRecording)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var acceptsFirstResponder: Bool { true }

    /// Update the displayed binding when not actively recording.
    func refresh(_ binding: HotKeyBinding) {
        current = binding
        title = binding.displayLabel
    }

    @objc private func toggleRecording() {
        isRecording ? stopRecording() : startRecording()
    }

    private func startRecording() {
        isRecording = true
        title = "Press shortcut…"
        onRecordingChange?(true)
        window?.makeFirstResponder(self)
    }

    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        title = current.displayLabel
        onRecordingChange?(false)
    }

    override func keyDown(with event: NSEvent) {
        guard isRecording else { super.keyDown(with: event); return }

        if event.keyCode == UInt16(kVK_Escape) {
            stopRecording()
            return
        }

        let modifiers = Self.carbonModifiers(from: event.modifierFlags)
        // Require ⌃, ⌥, or ⌘ so a global hotkey can't swallow ordinary typing.
        guard modifiers & UInt32(controlKey | optionKey | cmdKey) != 0 else {
            title = "Add ⌃ ⌥ or ⌘…"
            return
        }

        let newBinding = HotKeyBinding(keyCode: UInt32(event.keyCode),
                                       modifiers: modifiers,
                                       keyLabel: Self.keyLabel(for: event))
        isRecording = false
        onRecordingChange?(false)
        // Revert to the old label; updateNSView refreshes to the new one if the
        // parent accepts it (rejected combos keep the old binding).
        title = current.displayLabel
        onCommit?(newBinding)
    }

    override func resignFirstResponder() -> Bool {
        if isRecording { stopRecording() }
        return super.resignFirstResponder()
    }

    // MARK: - Conversion

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.option)  { m |= UInt32(optionKey) }
        if flags.contains(.shift)   { m |= UInt32(shiftKey) }
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    static func keyLabel(for event: NSEvent) -> String {
        if let special = specialKeys[Int(event.keyCode)] { return special }
        let chars = event.charactersIgnoringModifiers ?? ""
        return chars.isEmpty ? "?" : chars.uppercased()
    }

    private static let specialKeys: [Int: String] = [
        kVK_Space: "Space",
        kVK_Return: "↩",
        kVK_Tab: "⇥",
        kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_UpArrow: "↑",
        kVK_DownArrow: "↓",
    ]
}
