//
//  HotKeyAction.swift
//  Limelight
//
//  The set of commands that can be bound to a global hotkey. Each has a stable
//  rawValue (the persistence key), a human title for the Shortcuts preferences,
//  and a factory-default binding. The controller, menu, and toolbar all key off
//  these actions so labels stay in sync with the user's chosen shortcuts.
//

import Carbon

enum HotKeyAction: String, CaseIterable, Identifiable, Codable {
    case toggleAnnotation
    case toggleRing
    case toggleSpotlight
    case toggleLaser
    case toggleWhiteboard
    case toggleAutoFade
    case cycleTool
    case undo
    case clear
    case toggleToolbar
    case toggleZoom

    var id: String { rawValue }

    /// Shown in the Shortcuts preferences row.
    var title: String {
        switch self {
        case .toggleAnnotation: return "Annotation"
        case .toggleRing:       return "Cursor Ring"
        case .toggleSpotlight:  return "Spotlight"
        case .toggleLaser:      return "Laser"
        case .toggleWhiteboard: return "Whiteboard"
        case .toggleAutoFade:   return "Auto-Fade Ink"
        case .cycleTool:        return "Cycle Tool"
        case .undo:             return "Undo"
        case .clear:            return "Clear"
        case .toggleToolbar:    return "Show / Hide Toolbar"
        case .toggleZoom:       return "Zoom Region"
        }
    }

    var defaultBinding: HotKeyBinding {
        switch self {
        case .toggleAnnotation: return .init(keyCode: UInt32(kVK_ANSI_A), modifiers: HotKeyBinding.controlOption, keyLabel: "A")
        case .toggleRing:       return .init(keyCode: UInt32(kVK_ANSI_R), modifiers: HotKeyBinding.controlOption, keyLabel: "R")
        case .toggleSpotlight:  return .init(keyCode: UInt32(kVK_ANSI_S), modifiers: HotKeyBinding.controlOption, keyLabel: "S")
        case .toggleLaser:      return .init(keyCode: UInt32(kVK_ANSI_L), modifiers: HotKeyBinding.controlOption, keyLabel: "L")
        case .toggleWhiteboard: return .init(keyCode: UInt32(kVK_ANSI_W), modifiers: HotKeyBinding.controlOption, keyLabel: "W")
        case .toggleAutoFade:   return .init(keyCode: UInt32(kVK_ANSI_F), modifiers: HotKeyBinding.controlOption, keyLabel: "F")
        case .cycleTool:        return .init(keyCode: UInt32(kVK_ANSI_T), modifiers: HotKeyBinding.controlOption, keyLabel: "T")
        case .undo:             return .init(keyCode: UInt32(kVK_ANSI_Z), modifiers: HotKeyBinding.controlOption, keyLabel: "Z")
        case .clear:            return .init(keyCode: UInt32(kVK_ANSI_C), modifiers: HotKeyBinding.controlOption, keyLabel: "C")
        case .toggleToolbar:    return .init(keyCode: UInt32(kVK_ANSI_H), modifiers: HotKeyBinding.controlOption, keyLabel: "H")
        case .toggleZoom:       return .init(keyCode: UInt32(kVK_ANSI_M), modifiers: HotKeyBinding.controlOption, keyLabel: "M")
        }
    }

    /// Factory defaults keyed by rawValue, for the persisted Settings dictionary.
    static var defaultBindings: [String: HotKeyBinding] {
        Dictionary(uniqueKeysWithValues: allCases.map { ($0.rawValue, $0.defaultBinding) })
    }

    /// Resolve a stored (rawValue-keyed) dictionary into an action-keyed one,
    /// filling any missing entry with its default.
    static func resolve(_ stored: [String: HotKeyBinding]) -> [HotKeyAction: HotKeyBinding] {
        Dictionary(uniqueKeysWithValues: allCases.map { ($0, stored[$0.rawValue] ?? $0.defaultBinding) })
    }
}
