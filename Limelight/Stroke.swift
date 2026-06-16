//
//  Stroke.swift
//  Limelight
//
//  A single committed annotation, stored as a value object (tool + style +
//  geometry) so undo/clear can operate on whole strokes, and so each can be
//  rendered as its own CAShapeLayer.
//

import AppKit

/// The geometry a stroke carries, by tool family.
enum StrokeGeometry {
    case freehand([CGPoint])                    // pen, highlighter
    case segment(start: CGPoint, end: CGPoint)  // line, arrow
    case rect(CGRect)                           // rectangle, ellipse
}

struct Stroke {
    var tool: DrawingTool
    var color: NSColor
    var width: CGFloat
    var geometry: StrokeGeometry
}
