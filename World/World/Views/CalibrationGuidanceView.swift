//
//  CalibrationGuidanceView.swift
//  World
//

import Shared
import SwiftUI

struct CalibrationGuidanceView: View {
    let step: CalibrationStep

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: step == .complete ? "checkmark.circle.fill" : "scope")
                .font(.title)
                .foregroundStyle(step == .complete ? .green : .white)

            if let progress = step.guidanceProgress {
                Text(progress)
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
            }

            Text(step.guidanceHeadline)
                .font(.title2.bold())
                .foregroundStyle(.white)

            Text(step.guidanceInstruction)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.75))
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: 360)
        .background(Self.panelColor, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white, lineWidth: 2))
    }
}

extension CalibrationStep {
    var guidanceProgress: String? {
        switch self {
        case .idle: "Step 1 of 3"
        case .cast: "Step 2 of 3"
        case .reel: "Step 3 of 3"
        case .notStarted, .complete: nil
        }
    }

    var guidanceHeadline: String {
        switch self {
        case .notStarted: "Press \u{201C}Calibrate\u{201D} on your Rod"
        case .idle: "Hold your Rod still"
        case .cast: "Flick your Rod forward"
        case .reel: "Roll your Rod 360\u{00B0}"
        case .complete: "Your Rod is ready"
        }
    }

    var guidanceInstruction: String {
        switch self {
        case .notStarted: "Then follow three quick moves here. Your Rod buzzes after each one."
        case .idle: "Point it at this screen, the way you\u{2019}d wait for a bite."
        case .cast: "Pull back slightly, then flick. No buzz? Flick a little harder."
        case .reel: "Keep turning it over, like winding a reel, until it buzzes."
        case .complete: "You can start fishing."
        }
    }
}
