//
//  ReelPracticeView.swift
//  World
//

import SwiftUI

struct ReelPracticeView: View {
    let practice: ReelPractice

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Reeling Practice")
                .font(.fredokaBold(26))

            instruction("arrow.trianglehead.2.clockwise", "Screen shakes: roll your phone to reel.")
            instruction("gauge.with.needle", "Marker near the red: slow down.")
            instruction("water.waves", "Screen calms: rest your hands.")

            Divider().overlay(.white.opacity(0.4))

            Text("Had enough? Press \u{201C}I\u{2019}m Ready\u{201D} on your phone.")
                .font(.fredoka(17))
        }
        .foregroundStyle(.white)
        .padding(20)
        .frame(width: 320, alignment: .leading)
        .background(Self.panelColor.opacity(0.9), in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white, lineWidth: 2))
    }

    private func instruction(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .frame(width: 22)
            Text(text)
                .font(.fredoka(17))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct ReelPracticeOutcomeView: View {
    let practice: ReelPractice

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    private var message: String? {
        guard practice.isPaused else { return nil }
        return switch practice.lastOutcome {
        case nil: nil
        case .landed: "Landed!"
        case .snapped: "Snapped. Too fast."
        case .escaped: "Got away. Too slow."
        }
    }

    var body: some View {
        if let message {
            Text(message)
                .font(.fredokaBold(26))
                .foregroundStyle(.white)
                .padding(.horizontal, 24)
                .padding(.vertical, 14)
                .background(Self.panelColor, in: Capsule())
                .overlay(Capsule().stroke(.white, lineWidth: 2))
        }
    }
}
