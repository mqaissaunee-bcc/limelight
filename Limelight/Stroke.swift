//
//  Stroke.swift
//  Limelight
//
//  A single freehand annotation stroke, stored as a value object (geometry plus
//  how to draw it) so undo/clear can operate on whole strokes cleanly.
//

import AppKit

struct Stroke {
    var path: NSBezierPath
    var color: NSColor
    var width: CGFloat
}
