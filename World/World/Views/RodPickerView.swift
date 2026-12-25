//
//  RodPickerView.swift
//  World
//

import Shared
import SwiftUI

struct RodPickerView: View {
    let rods: [NearbyRod]
    let onChoose: (NearbyRod) -> Void

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 120), spacing: 12, alignment: .leading)],
            alignment: .leading,
            spacing: 12
        ) {
            ForEach(rods) { rod in
                Button(rod.name) { onChoose(rod) }
                    .buttonStyle(PrimaryPillButtonStyle())
            }
        }
    }
}

struct PrimaryPillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.fredokaBold(17))
            .foregroundStyle(MainMenuView.ink)
            .padding(.horizontal, 22)
            .padding(.vertical, 10)
            .background(MainMenuView.cream, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
