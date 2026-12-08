//
//  ZoomCapture.swift
//  Limelight
//
//  Zoom Region: a live picture of one fixed rectangle of one display, from
//  ScreenCaptureKit. The rectangle never moves, so whatever scrolls under it
//  scrolls in the picture. Needs the Screen Recording permission.
//

import AppKit
import CoreGraphics
import CoreMedia
import CoreVideo
import IOSurface
import ScreenCaptureKit

enum ZoomCaptureError: Error {
    /// The display the selection was made on is no longer available to capture.
    case displayNotFound
}

/// Carries a frame from the capture queue to the main actor. The surface is
/// only read (handed to a layer) after the hop, never written.
private struct FrameBox: @unchecked Sendable {
    let surface: IOSurface
}

final class ZoomCapture: NSObject, SCStreamOutput, SCStreamDelegate {

    /// Called on the main actor with each new frame.
    var onFrame: ((IOSurface) -> Void)?
    /// Called on the main actor if the system ends the capture.
    var onStop: (() -> Void)?

    private var stream: SCStream?
    private let frameQueue = DispatchQueue(label: "Limelight.ZoomCapture.frames")

    /// Start capturing.
    /// - Parameters:
    ///   - displayID: the display the rectangle is on.
    ///   - sourceRect: the rectangle, in that display's points, measured from
    ///     its TOP-left corner (ScreenCaptureKit's convention).
    ///   - pixelSize: the size of the picture to produce, in pixels.
    ///   - excludedWindowNumber: a window to leave out of the picture (the zoom
    ///     panel itself, which covers the rectangle when full screen).
    func start(displayID: CGDirectDisplayID, sourceRect: CGRect, pixelSize: CGSize,
               excludedWindowNumber: Int) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ZoomCaptureError.displayNotFound
        }
        // Leave the zoom panel out of its own picture. Excluding Limelight as an
        // app (and then letting its other windows back in) does not depend on
        // the brand-new panel already being in the system's window list; only
        // if Limelight itself is somehow not listed, fall back to the window.
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == ownPID }
        let filter: SCContentFilter
        if let ownApp = content.applications.first(where: { $0.processID == ownPID }) {
            // The ring, laser and ink windows stay in, so they show enlarged.
            let keep = ownWindows.filter { Int($0.windowID) != excludedWindowNumber }
            filter = SCContentFilter(display: display, excludingApplications: [ownApp], exceptingWindows: keep)
        } else {
            let excluded = ownWindows.filter { Int($0.windowID) == excludedWindowNumber }
            filter = SCContentFilter(display: display, excludingWindows: excluded)
        }

        let configuration = SCStreamConfiguration()
        configuration.sourceRect = sourceRect
        configuration.width = max(1, Int(pixelSize.width.rounded()))
        configuration.height = max(1, Int(pixelSize.height.rounded()))
        configuration.scalesToFit = true
        configuration.showsCursor = true          // the pointer appears, enlarged, in the picture
        configuration.minimumFrameInterval = CMTime(value: 1, timescale: 30)
        configuration.queueDepth = 3
        configuration.pixelFormat = kCVPixelFormatType_32BGRA

        let stream = SCStream(filter: filter, configuration: configuration, delegate: self)
        try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: frameQueue)
        try await stream.startCapture()
        self.stream = stream
    }

    func stop() {
        guard let stream else { return }
        self.stream = nil
        onFrame = nil
        onStop = nil
        stream.stopCapture { _ in }
    }

    // MARK: - SCStreamOutput

    nonisolated func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                            of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false)
                as? [[SCStreamFrameInfo: Any]],
              let rawStatus = attachments.first?[SCStreamFrameInfo.status] as? Int,
              SCFrameStatus(rawValue: rawStatus) == .complete,     // skip "nothing changed" frames
              let pixelBuffer = sampleBuffer.imageBuffer,
              let surfaceRef = CVPixelBufferGetIOSurface(pixelBuffer)?.takeUnretainedValue() else { return }

        let box = FrameBox(surface: unsafeBitCast(surfaceRef, to: IOSurface.self))
        Task { @MainActor [weak self] in
            self?.onFrame?(box.surface)
        }
    }

    // MARK: - SCStreamDelegate

    nonisolated func stream(_ stream: SCStream, didStopWithError error: any Error) {
        Task { @MainActor [weak self] in
            NSLog("Limelight zoom: capture stopped by the system: \(error)")
            guard let self, self.stream != nil else { return }
            self.stream = nil
            self.onStop?()
        }
    }
}
