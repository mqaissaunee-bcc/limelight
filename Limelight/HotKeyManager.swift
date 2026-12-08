//
//  HotKeyManager.swift
//  Limelight
//
//  System-wide global hotkeys via Carbon's RegisterEventHotKey. These fire even
//  while the overlay is capturing the mouse, so the annotation toggle is always
//  a guaranteed way out. Carbon is a system framework (not a dependency) and
//  this API needs no Accessibility permission.
//
//  Bindings are user-editable: `configure` installs the handlers once, `update`
//  re-registers when the user changes a shortcut, and `suspend`/`resume` release
//  the hotkeys while a new one is being recorded in Preferences (so the combo
//  reaches the recorder instead of firing its command).
//

import AppKit
import Carbon

@MainActor
final class HotKeyManager: NSObject {

    /// Four-char signature identifying this app's hotkeys ('LMLT').
    private static let signature = OSType(0x4C4D4C54)

    // MARK: - State

    private var eventHandler: EventHandlerRef?
    private var hotKeyRefs: [EventHotKeyRef?] = []
    private var actionByID: [UInt32: @MainActor () -> Void] = [:]
    private var nextID: UInt32 = 1

    private var handlers: [HotKeyAction: @MainActor () -> Void] = [:]
    private var bindings: [HotKeyAction: HotKeyBinding] = [:]
    private var suspended = false

    /// The temporary Escape hotkey (see `setEscape`). Kept apart from the
    /// user's bindings so re-registering those never drops it.
    private static let escapeID: UInt32 = 9_000
    private var escapeRef: EventHotKeyRef?
    private var escapeAction: (@MainActor () -> Void)?

    // MARK: - Public API

    /// Register (or, with nil, release) a global Escape hotkey. Used while a
    /// zoom is up: its windows never take keyboard focus, so Escape cannot
    /// reach them the ordinary way. While registered, Escape does not reach the
    /// app underneath.
    func setEscape(_ action: (@MainActor () -> Void)?) {
        if let escapeRef {
            UnregisterEventHotKey(escapeRef)
            self.escapeRef = nil
        }
        escapeAction = action
        guard action != nil else { return }

        installHandler()
        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.escapeID)
        let status = RegisterEventHotKey(UInt32(kVK_Escape), 0, hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr {
            escapeRef = ref
        } else {
            NSLog("Limelight: failed to register Escape (status \(status))")
        }
    }

    /// Install the shared event handler and register the initial bindings.
    func configure(handlers: [HotKeyAction: @MainActor () -> Void],
                   bindings: [HotKeyAction: HotKeyBinding]) {
        self.handlers = handlers
        self.bindings = bindings
        installHandler()
        registerAll()
    }

    /// Apply a new set of bindings (e.g. after the user edits one).
    func update(bindings: [HotKeyAction: HotKeyBinding]) {
        self.bindings = bindings
        if !suspended { registerAll() }
    }

    /// Release all hotkeys so the next key combo reaches the app (used while
    /// recording a shortcut). No-op if already suspended.
    func suspend() {
        guard !suspended else { return }
        suspended = true
        unregisterAll()
    }

    func resume() {
        guard suspended else { return }
        suspended = false
        registerAll()
    }

    func unregister() {
        unregisterAll()
        setEscape(nil)
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
    }

    // MARK: - Registration

    private func registerAll() {
        unregisterAll()
        for action in HotKeyAction.allCases {
            guard let binding = bindings[action], let handler = handlers[action] else { continue }
            add(keyCode: binding.keyCode, modifiers: binding.modifiers, action: handler)
        }
    }

    private func unregisterAll() {
        for ref in hotKeyRefs where ref != nil {
            UnregisterEventHotKey(ref)
        }
        hotKeyRefs.removeAll()
        actionByID.removeAll()
        nextID = 1
    }

    private func add(keyCode: UInt32, modifiers: UInt32, action: @escaping @MainActor () -> Void) {
        let id = nextID
        nextID += 1
        actionByID[id] = action

        var ref: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: id)
        let status = RegisterEventHotKey(keyCode, modifiers, hotKeyID,
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr {
            hotKeyRefs.append(ref)
        } else {
            NSLog("Limelight: failed to register hotkey (status \(status))")
        }
    }

    // MARK: - Carbon handler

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

    @objc private func fire(_ id: NSNumber) {
        if id.uint32Value == Self.escapeID {
            escapeAction?()
            return
        }
        actionByID[id.uint32Value]?()
    }
}
