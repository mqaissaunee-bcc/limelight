//
//  AdaptiveStack.swift
//  Limelight
//
//  Lays its content out in an HStack or a VStack depending on the toolbar's
//  orientation, so the same toolbar body docks horizontally or vertically.
//

import SwiftUI

struct AdaptiveStack<Content: View>: View {
    let orientation: ToolbarOrientation
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        if orientation.isVertical {
            VStack(spacing: spacing) { content() }
        } else {
            HStack(spacing: spacing) { content() }
        }
    }
}
