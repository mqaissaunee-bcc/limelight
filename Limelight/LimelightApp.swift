import SwiftUI
import AppKit

@main
struct LimelightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Limelight", systemImage: "cursorarrow.rays") {
            MenuContent(overlay: appDelegate.overlayController,
                        openPreferences: { appDelegate.preferences.show() })
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuContent: View {
    @ObservedObject var overlay: OverlayController
    var openPreferences: () -> Void

    var body: some View {
        Button("\(overlay.isRingVisible ? "Cursor Ring: On" : "Cursor Ring: Off")  \(HotKeyManager.toggleRing.displayLabel)") {
            overlay.toggleRing()
        }
        Button("\(overlay.isSpotlightOn ? "Spotlight: On" : "Spotlight: Off")  \(HotKeyManager.toggleSpotlight.displayLabel)") {
            overlay.toggleSpotlight()
        }
        Button("\(overlay.isLaserOn ? "Laser: On" : "Laser: Off")  \(HotKeyManager.toggleLaser.displayLabel)") {
            overlay.toggleLaser()
        }
        Button("\(overlay.isAnnotating ? "Annotation: On" : "Annotation: Off")  \(HotKeyManager.toggleAnnotation.displayLabel)") {
            overlay.toggleAnnotation()
        }
        Button("\(overlay.isAutoFade ? "Auto-Fade Ink: On" : "Auto-Fade Ink: Off")  \(HotKeyManager.toggleAutoFade.displayLabel)") {
            overlay.toggleAutoFade()
        }
        Button("Undo  \(HotKeyManager.undo.displayLabel)") { overlay.undo() }
        Button("Clear  \(HotKeyManager.clear.displayLabel)") { overlay.clear() }
        Divider()
        Button("\(overlay.isToolbarVisible ? "Hide Toolbar" : "Show Toolbar")  \(HotKeyManager.toggleToolbar.displayLabel)") {
            overlay.toggleToolbar()
        }
        Divider()
        Button("Preferences…") { openPreferences() }
            .keyboardShortcut(",", modifiers: .command)
        Button("Quit Limelight") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
