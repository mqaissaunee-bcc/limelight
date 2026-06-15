import SwiftUI
import AppKit

@main
struct LimelightApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra("Limelight", systemImage: "cursorarrow.rays") {
            MenuContent(overlay: appDelegate.overlayController)
        }
        .menuBarExtraStyle(.menu)
    }
}

private struct MenuContent: View {
    @ObservedObject var overlay: OverlayController

    var body: some View {
        Button(overlay.isVisible ? "Cursor Ring: On" : "Cursor Ring: Off") {
            overlay.toggle()
        }
        Button("Annotation: Off") { /* Phase 4 */ }
        Divider()
        Button("Quit Limelight") { NSApplication.shared.terminate(nil) }
            .keyboardShortcut("q")
    }
}
