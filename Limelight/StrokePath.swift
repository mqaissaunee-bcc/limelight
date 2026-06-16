//
//  StrokePath.swift
//  Limelight
//
//  Builds the CGPath for a stroke's tool + geometry. Used for both the live
//  rubber-band preview while dragging and the committed shape, so they always
//  match exactly.
//

import CoreGraphics
import Foundation

enum StrokePath {

    /// Length of each arrowhead barb, in points.
    static let arrowheadLength: CGFloat = 18
    /// Half-angle of the arrowhead opening, in radians.
    static let arrowheadAngle: CGFloat = .pi / 7

    static func cgPath(tool: DrawingTool, geometry: StrokeGeometry) -> CGPath {
        let path = CGMutablePath()
        switch geometry {
        case .freehand(let points):
            guard let first = points.first else { break }
            path.move(to: first)
            for point in points.dropFirst() { path.addLine(to: point) }

        case .segment(let start, let end):
            path.move(to: start)
            path.addLine(to: end)
            if tool == .arrow { addArrowhead(to: path, start: start, end: end) }

        case .rect(let rect):
            if tool == .ellipse {
                path.addEllipse(in: rect)
            } else {
                path.addRect(rect)
            }
        }
        return path
    }

    /// An open "V" barb at `end`, opening back toward `start`.
    private static func addArrowhead(to path: CGMutablePath, start: CGPoint, end: CGPoint) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let length = arrowheadLength
        let left = CGPoint(x: end.x - length * cos(angle - arrowheadAngle),
                           y: end.y - length * sin(angle - arrowheadAngle))
        let right = CGPoint(x: end.x - length * cos(angle + arrowheadAngle),
                            y: end.y - length * sin(angle + arrowheadAngle))
        path.move(to: left)
        path.addLine(to: end)
        path.addLine(to: right)
    }
}
