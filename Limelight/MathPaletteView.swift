//
//  MathPaletteView.swift
//  Limelight
//
//  The symbol picker shown from the math tool. Tapping a symbol inserts it into
//  the active math text entry (via the controller). Because the toolbar is a
//  non-activating panel, clicking here doesn't steal focus from the entry.
//

import SwiftUI

struct MathPaletteView: View {
    var insert: (String) -> Void

    @State private var category = 0

    private let columns = Array(repeating: GridItem(.fixed(32), spacing: 4), count: 6)

    var body: some View {
        VStack(spacing: 8) {
            Picker("", selection: $category) {
                ForEach(MathSymbols.categories.indices, id: \.self) { index in
                    Text(MathSymbols.categories[index].name).tag(index)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(MathSymbols.categories[category].symbols, id: \.self) { symbol in
                    Button {
                        insert(symbol)
                    } label: {
                        Text(symbol)
                            .font(.system(size: 17))
                            .frame(width: 32, height: 30)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("Tip: type \\alpha, x^2, or a_1 — they expand on Return.")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(width: 280)
    }
}
