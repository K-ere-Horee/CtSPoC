//
//  RodStatusBadge.swift
//  World
//

import Shared
import SwiftUI

/// Connection status pill in the Main Menu's top-right corner, away from the prompt so the headline
/// stays the only thing to read in the left column. Shows the link state only; calibration progress
/// belongs to the prompt it explains. The dark fill keeps the label legible wherever the
/// illustration crops behind it, and the outline separates it from Scott's equally dark tail.
struct RodStatusBadge: View {
    let connectionState: ConnectionState
    let rodName: String?
    let isCompact: Bool

    var body: some View {
        HStack(spacing: 8) {
            indicator
            Text(label)
                .font(.fredoka(isCompact ? 15 : 17))
                .foregroundStyle(MainMenuView.cream)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(MainMenuView.deepWater.opacity(0.75), in: Capsule(style: .circular))
        .overlay(Capsule(style: .circular).stroke(MainMenuView.cream.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var indicator: some View {
        switch connectionState {
        case .ready, .streaming:
            Circle().fill(Color(red: 0.45, green: 0.85, blue: 0.5)).frame(width: 9, height: 9)
        case .disconnected, .failed:
            Circle().fill(Color(red: 0.95, green: 0.5, blue: 0.4)).frame(width: 9, height: 9)
        case .idle, .searching, .connecting:
            SearchingSpinner()
        }
    }

    private var label: String {
        switch connectionState {
        case .idle, .searching: "Searching for Rod\u{2026}"
        case .connecting: "Connecting to Rod\u{2026}"
        case .ready, .streaming: "\(RodName.isUnique(rodName) ? rodName ?? "Rod" : "Rod") connected"
        case .disconnected: "Rod disconnected"
        case .failed: "Connection failed"
        }
    }
}

/// Small arc spinner for the searching/connecting states. Drawn by hand (not `ProgressView`) so it
/// takes the menu's cream color at the label's size, and stays still under Reduce Motion.
private struct SearchingSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isSpinning = false

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(MainMenuView.cream, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 11, height: 11)
            .rotationEffect(.degrees(isSpinning ? 360 : 0))
            .animation(
                reduceMotion ? nil : .linear(duration: 0.9).repeatForever(autoreverses: false),
                value: isSpinning
            )
            .onAppear { isSpinning = true }
    }
}
