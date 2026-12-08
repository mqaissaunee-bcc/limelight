import SwiftUI
import AppKit

@main
struct LimelightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Limelight", systemImage: "cursorarrow.rays") {
            MenuContent(overlay: appDelegate.overlayController,
                        settings: appDelegate.settings,
                        openPreferences: { appDelegate.preferences.show() })
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuContent: View {
    @ObservedObject var overlay: OverlayController
    @ObservedObject var settings: Settings
    var openPreferences: () -> Void

    /// The version set in the Xcode project (MARKETING_VERSION), e.g. "1.1".
    private static let version =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

    var body: some View {
        // Not a button, so the menu shows it greyed out: it only states the version.
        Text("Limelight \(Self.version)")
        Divider()
        Button("\(overlay.isRingVisible ? "Cursor Ring: On" : "Cursor Ring: Off")  \(settings.displayLabel(.toggleRing))") {
            overlay.toggleRing()
        }
        Button("\(overlay.isSpotlightOn ? "Spotlight: On" : "Spotlight: Off")  \(settings.displayLabel(.toggleSpotlight))") {
            overlay.toggleSpotlight()
        }
        Button("\(overlay.isLaserOn ? "Laser: On" : "Laser: Off")  \(settings.displayLabel(.toggleLaser))") {
            overlay.toggleLaser()
        }
        Button("\(overlay.isAnnotating ? "Annotation: On" : "Annotation: Off")  \(settings.displayLabel(.toggleAnnotation))") {
            overlay.toggleAnnotation()
        }
        Button("\(overlay.isWhiteboardOn ? "Whiteboard: On" : "Whiteboard: Off")  \(settings.displayLabel(.toggleWhiteboard))") {
            overlay.toggleWhiteboard()
        }
        Button("\(overlay.isZoomOn ? "Zoom Region: On" : "Zoom Region: Off")  \(settings.displayLabel(.toggleZoom))") {
            overlay.toggleZoom()
        }
        Button("\(overlay.isAutoFade ? "Auto-Fade Ink: On" : "Auto-Fade Ink: Off")  \(settings.displayLabel(.toggleAutoFade))") {
            overlay.toggleAutoFade()
        }
        Button("Undo  \(settings.displayLabel(.undo))") { overlay.undo() }
        Button("Clear  \(settings.displayLabel(.clear))") { overlay.clear() }
        Divider()
        Button("\(overlay.isToolbarVisible ? "Hide Toolbar" : "Show Toolbar")  \(settings.displayLabel(.toggleToolbar))") {
            overlay.toggleToolbar()
        }
        Divider()
        Button("Preferences…") { openPreferences() }
            .keyboardShortcut(",", modifiers: .command)
        Button("Quit Limelight") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
