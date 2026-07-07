//
//  TextEntryView.swift
//  Limelight
//
//  The in-place editor used by the text tool. Return commits the text,
//  Shift+Return inserts a line break, and Escape discards it. Both outcomes are
//  reported to AnnotationView via callbacks, which bakes the committed text into
//  a CATextLayer in the same annotation pipeline as strokes.
//

import AppKit

final class TextEntryView: NSTextView {

    var onCommit: (() -> Void)?
    var onCancel: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: // Return / keypad Enter
            if event.modifierFlags.contains(.shift) {
                super.keyDown(with: event) // insert a newline
            } else {
                onCommit?()
            }
        case 53: // Escape
            onCancel?()
        default:
            super.keyDown(with: event)
        }
    }
}
