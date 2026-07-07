//
//  HotKeyBinding.swift
//  Limelight
//
//  A persisted, user-editable global-hotkey definition: a virtual key code plus
//  Carbon modifier mask, with a stored display label for the key itself (so we
//  can render "⌃⌥A" without re-translating the key code). Carbon virtual key
//  codes match the ones NSEvent reports, so a binding recorded from an NSEvent
//  feeds straight into RegisterEventHotKey.
//

import Carbon

struct HotKeyBinding: Codable, Equatable {
    /// Virtual key code (kVK_*), shared between NSEvent and Carbon.
    var keyCode: UInt32
    /// Carbon modifier mask (controlKey/optionKey/shiftKey/cmdKey).
    var modifiers: UInt32
    /// Display text for the key itself, e.g. "A", "Space", "←".
    var keyLabel: String

    /// Apple-order modifier glyphs followed by the key, e.g. "⌃⌥A".
    var displayLabel: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey)  != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey)   != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey)     != 0 { s += "⌘" }
        return s + keyLabel
    }

    /// True if two bindings fire on the same physical combo.
    func conflicts(with other: HotKeyBinding) -> Bool {
        keyCode == other.keyCode && modifiers == other.modifiers
    }

    /// The app's standard ⌃⌥ modifier pair, used by the factory defaults.
    static let controlOption = UInt32(controlKey | optionKey)
}
