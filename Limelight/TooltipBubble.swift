//
//  TooltipBubble.swift
//  Limelight
//
//  The little text bubble shown by TooltipPanel. Styled to match the toolbar so
//  hints read as part of the same control surface.
//

import SwiftUI

struct TooltipBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(.primary)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(.white.opacity(0.18))
                    )
            )
            .fixedSize()
    }
}
