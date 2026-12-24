//
//  CalibrationControls.swift
//  Rod
//

import Shared
import SwiftUI

/// The one button that starts calibration, then a short reminder of the current step. The full
/// instructions are on World, where the player is looking.
struct CalibrationControls: View {
    let step: CalibrationStep
    let canStart: Bool
    let onStart: () -> Void
    let onCancel: () -> Void

    var body: some View {
        if step.isInProgress {
            VStack(spacing: 12) {
                Text(title)
                    .font(.title.bold())
                Text("Follow the steps on your Mac. Your iPhone buzzes after each one.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Button("Cancel", action: onCancel)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
            }
            .multilineTextAlignment(.center)
        } else {
            Button(action: onStart) {
                Label("Calibrate", systemImage: "scope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canStart)
        }
    }

    private var title: String {
        switch step {
        case .idle: "Hold still"
        case .cast: "Flick forward"
        case .reel: "Roll 360\u{00B0}"
        case .notStarted, .complete: ""
        }
    }
}
