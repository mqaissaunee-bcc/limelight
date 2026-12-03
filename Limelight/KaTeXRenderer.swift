//
//  KaTeXRenderer.swift
//  Limelight
//
//  Renders LaTeX to a transparent image using KaTeX in an offscreen WKWebView.
//  KaTeX (JS + CSS + fonts) is bundled fully inline in KaTeXBundle.html, so this
//  works completely offline with no external resources. (To move to a newer
//  KaTeX, rebuild that file with tools/build_katex_bundle.py.) Rendering is async and
//  happens on commit (not live), which is why the math tool bakes the result to
//  an image placed on the canvas.
//

import AppKit
import WebKit

@MainActor
final class KaTeXRenderer: NSObject, WKNavigationDelegate {

    private let webView: WKWebView
    private let hostWindow: NSWindow
    private var isLoaded = false
    private var pending: [() -> Void] = []

    override init() {
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 200, height: 100),
                            configuration: WKWebViewConfiguration())
        // Host on-screen (so the compositor actually renders it) but nearly
        // transparent and below the overlay, so it isn't visible in use.
        hostWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
                              styleMask: [.borderless], backing: .buffered, defer: false)
        super.init()

        hostWindow.isOpaque = false
        hostWindow.backgroundColor = .clear
        hostWindow.alphaValue = 0.02
        hostWindow.ignoresMouseEvents = true
        hostWindow.level = .normal
        hostWindow.contentView = webView
        hostWindow.orderFrontRegardless()

        webView.navigationDelegate = self
        if #available(macOS 12.0, *) { webView.underPageBackgroundColor = .clear }
        // Transparent background so only the glyphs show. (Stable private key.)
        webView.setValue(false, forKey: "drawsBackground")

        if let url = Bundle.main.url(forResource: "KaTeXBundle", withExtension: "html"),
           let html = try? String(contentsOf: url, encoding: .utf8) {
            webView.loadHTMLString(html, baseURL: nil)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        pending.forEach { $0() }
        pending.removeAll()
    }

    /// Render `latex` at `fontSize` in `color`, calling back with a transparent
    /// image (nil on failure). Requests before the bundle finishes loading queue.
    func render(latex: String, fontSize: CGFloat, color: NSColor,
                completion: @escaping (NSImage?) -> Void) {
        let work: () -> Void = { [weak self] in
            self?.performRender(latex: latex, fontSize: fontSize, color: color, completion: completion)
        }
        if isLoaded { work() } else { pending.append(work) }
    }

    private func performRender(latex: String, fontSize: CGFloat, color: NSColor,
                               completion: @escaping (NSImage?) -> Void) {
        let js = "renderMath(\(Self.jsString(latex)), \(Int(fontSize)), \(Self.jsString(Self.cssColor(color))))"
        webView.evaluateJavaScript(js) { [weak self] result, _ in
            guard let self else { return }
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let width = object["width"] as? Double,
                  let height = object["height"] as? Double,
                  width > 0, height > 0 else {
                completion(nil)
                return
            }

            let size = NSSize(width: width, height: height)
            self.hostWindow.setContentSize(size)
            self.webView.frame = NSRect(origin: .zero, size: size)

            // Let layout settle before snapshotting.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                let config = WKSnapshotConfiguration()
                config.rect = NSRect(origin: .zero, size: size)
                config.afterScreenUpdates = true
                self.webView.takeSnapshot(with: config) { image, _ in
                    completion(image)
                }
            }
        }
    }

    /// JSON-encode so LaTeX backslashes/quotes are safely escaped for JS.
    private static func jsString(_ string: String) -> String {
        (try? JSONEncoder().encode(string)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    }

    private static func cssColor(_ color: NSColor) -> String {
        let rgb = color.usingColorSpace(.sRGB) ?? color
        return String(format: "#%02X%02X%02X",
                      Int(rgb.redComponent * 255),
                      Int(rgb.greenComponent * 255),
                      Int(rgb.blueComponent * 255))
    }
}
