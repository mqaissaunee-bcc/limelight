//
//  HotKeyManager.swift
//  Limelight
//
//  System-wide global hotkeys via Carbon's RegisterEventHotKey. These fire even
//  while the overlay is capturing the mouse, so the annotation toggle is always
//  a guaranteed way out. Carbon is a system framework (not a dependency) and
//  this API needs no Accessibility permission.
//

import AppKit
import Carbon

@MainActor
final class HotKeyManager: NSObject {

    struct Shortcut {
        let keyCode: UInt32
        let carbonModifiers: UInt32
        /// Human-readable form (e.g. "⌃⌥A") appended to menu labels.
        let displayLabel: String
    }

    // MARK: - Default shortcuts (tweak these freely)

    private static let controlOption = UInt32(controlKey | optionKey)

    static let toggleAnnotation = Shortcut(keyCode: UInt32(kVK_ANSI_A), carbonModifiers: controlOption, displayLabel: "⌃⌥A")
    static let toggleRing       = Shortcut(keyCode: UInt32(kVK_ANSI_R), carbonModifiers: controlOption, displayLabel: "⌃⌥R")
    static let toggleSpotlight  = Shortcut(keyCode: UInt32(kVK_ANSI_S), carbonModifiers: controlOption, displayLabel: "⌃⌥S")
    static let toggleLaser      = Shortcut(keyCode: UInt32(kVK_ANSI_L), carbonModifiers: controlOption, displayLabel: "⌃⌥L")
    static let toggleAutoFade   = Shortcut(keyCode: UInt32(kVK_ANSI_F), carbonModifiers: controlOption, displayLabel: "⌃⌥F")
    static let cycleTool        = Shortcut(keyCode: UInt32(kVK_ANSI_T), carbonModifiers: controlOption, displayLabel: "⌃⌥T")
    static let undo             = Shortcut(keyCode: UInt32(kVK_ANSI_Z), carbonModifiers: controlOption, displayLabel: "⌃⌥Z")
    static let clear            = Shortcut(keyCode: UInt32(kVK_ANSI_C), carbonModifiers: controlOption, displayLabel: "⌃⌥C")
    static let toggleToolbar    = Shortcut(keyCode: UInt32(kVK_ANSI_H), carbonModifiers: controlOption, displayLabel: "⌃⌥H")

    /// Four-char signature identifying this app's hotkeys ('LMLT').
    private static let signature = OSType(0x4C4D4C54)

    // MARK: - State

    private var eventHandler: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var actions: [UInt32: @MainActor () -> Void] = [:]
    private var nextID: UInt32 = 1

    // MARK: - Registration

    func register(toggleAnnotation: @escaping @MainActor () -> Void,
                  toggleRing: @escaping @MainActor () -> Void,
                  toggleSpotlight: @escaping @MainActor () -> Void,
                  toggleLaser: @escaping @MainActor () -> Void,
                  toggleAutoFade: @escaping @MainActor () -> Void,
                  cycleTool: @escaping @MainActor () -> Void,
                  undo: @escaping @MainActor () -> Void,
                  clear: @escaping @MainActor () -> Void,
                  toggleToolbar: @escaping @MainActor () -> Void) {
        installHandler()
        add(Self.toggleAnnotation, action: toggleAnnotation)
        add(Self.toggleRing, action: toggleRing)
        add(Self.toggleSpotlight, action: toggleSpotlight)
        add(Self.toggleLaser, action: toggleLaser)
        add(Self.toggleAutoFade, action: toggleAutoFade)
        add(Self.cycleTool, action: cycleTool)
        add(Self.undo, action: undo)
        add(Self.clear, action: clear)
        add(Self.toggleToolbar, action: toggleToolbar)
    }

    func unregister() {
        for ref in hotKeyRefs where ref != nil {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        actions.removeAll()
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
    }

    // MARK: - Internals

    private func installHandler() {
        guard eventHandler == nil else { return }

        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                 eventKind: UInt32(kEventHotKeyPressed))
        let userData = Unmanaged.passUnretained(self).toOpaque()

        // Carbon hot-key events are delivered on the main thread; `perform` is a
        // legal nonisolated hop onto `fire(_:)` (back-deployable to macOS 13).
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData -> OSStatus in
            guard let event, let userData else { return OSStatus(eventNotHandledErr) }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(event,
                                           EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID),
                                           nil,
                                           MemoryLayout<EventHotKeyID>.size,
                                           nil,
                                           &hotKeyID)
            guard status == noErr else { return status }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            _ = manager.perform(#selector(HotKeyManager.fire(_:)), with: NSNumber(value: hotKeyID.id))
            return noErr
        }, 1, &spec, userData, &eventHandler)
    }

    private func add(_ shortcut: Shortcut, action: @escaping @MainActor () -> Void) {
        let id = nextID
        nextID += 1
        actions[id] = action

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(shortcut.keyCode,
                                         shortcut.carbonModifiers,
                                         hotKeyID,
                                         GetApplicationEventTarget(),
                                         0,
                                         &ref)
        if status == noErr {
            hotKeyRefs.append(ref)
        } else {
            NSLog("Limelight: failed to register hotkey \(shortcut.displayLabel) (status \(status))")
        }
    }

    @objc private func fire(_ id: NSNumber) {
        actions[id.uint32Value]?()
    }
}
