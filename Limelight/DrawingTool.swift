//
//  DrawingTool.swift
//  Limelight
//
//  The selectable annotation tools. The active tool is held by the controller
//  and persists across strokes; ⌃⌥T cycles through them in this order.
//

import Foundation

enum DrawingTool: String, CaseIterable, Identifiable {
    case pen
    case highlighter
    case text
    case math
    case line
    case arrow
    case rectangle
    case ellipse

    var id: String { rawValue }

    /// SF Symbol shown on the toolbar tool button.
    var symbolName: String {
        switch self {
        case .pen:         return "pencil.tip"
        case .highlighter: return "highlighter"
        case .text:        return "textformat"
        case .math:        return "function"
        case .line:        return "line.diagonal"
        case .arrow:       return "arrow.up.right"
        case .rectangle:   return "rectangle"
        case .ellipse:     return "circle"
        }
    }

    /// Tooltip / accessibility label.
    var label: String {
        switch self {
        case .pen:         return "Pen"
        case .highlighter: return "Highlighter"
        case .text:        return "Text"
        case .math:        return "Math"
        case .line:        return "Line"
        case .arrow:       return "Arrow"
        case .rectangle:   return "Rectangle"
        case .ellipse:     return "Ellipse"
        }
    }

    /// Freehand tools build a polyline from dragged points; the shapes are
    /// defined by the drag's start and current/end point.
    var isFreehand: Bool {
        self == .pen || self == .highlighter
    }

    /// The text and math tools place a typed label on click rather than dragging.
    var usesTextEntry: Bool { self == .text || self == .math }

    /// The math tool adds the symbol palette and shorthand expansion.
    var isMath: Bool { self == .math }

    /// True for the shape tools folded behind the toolbar's "Shapes" popover.
    var isShape: Bool { !isFreehand && !usesTextEntry }

    /// The tools shown as primary buttons in the annotation section.
    static let primaries: [DrawingTool] = [.pen, .highlighter, .text, .math]

    /// The shape tools collapsed behind the "Shapes" popover.
    static let shapes: [DrawingTool] = [.line, .arrow, .rectangle, .ellipse]
}
