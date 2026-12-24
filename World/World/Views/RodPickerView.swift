//
//  RodPickerView.swift
//  World
//

import Shared
import SwiftUI

/// One button per nearby Rod, shown in the Main Menu's prompt when World can't tell which one is
/// the player's. Each label matches the number on that phone's own screen.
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

/// The Main Menu's only filled button, for getting the Rod connected — the one thing the player can
/// do on this Mac to make progress.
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
