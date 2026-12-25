//
//  MainMenuView.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 19/07/26.
//

import Shared
import SwiftUI

struct MainMenuView: View {
    let connectionState: ConnectionState
    let rodChoices: [NearbyRod]
    let pairedDeviceName: String?
    let hasPairedDevice: Bool
    let calibrationStep: CalibrationStep
    let onChooseRod: (NearbyRod) -> Void
    let onForgetDevice: () -> Void
    let onResetProgression: () -> Void
    let onRetryConnection: () -> Void
    let onShowOnboarding: () -> Void

    @State private var isShowingCredits = false
    @State private var isConfirmingReset = false

    static let cream = Color(red: 0.96, green: 0.92, blue: 0.84)
    static let ink = Color(red: 0.16, green: 0.12, blue: 0.09)
    static let deepWater = Color(red: 0.05, green: 0.23, blue: 0.27)

    private var isRodReady: Bool {
        connectionState == .ready || connectionState == .streaming
    }

    private var isCalibrating: Bool {
        isRodReady && calibrationStep != .complete
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.height < 700

            ZStack(alignment: .leading) {
                backgroundImage

                VStack(alignment: .leading, spacing: 0) {
                    bundleImage("logo_cts")
                        .resizable()
                        .scaledToFit()
                        .frame(width: isCompact ? 220 : 320)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)

                    Spacer(minLength: isCompact ? 20 : 40)

                    prompt(isCompact: isCompact)

                    menu
                        .padding(.top, isCompact ? 24 : 44)

                    Spacer(minLength: isCompact ? 20 : 40)

                    footer
                }
                .frame(maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, isCompact ? 44 : 72)
                .padding(.vertical, isCompact ? 36 : 60)

                RodStatusBadge(connectionState: connectionState, rodName: pairedDeviceName, isCompact: isCompact)
                    .padding(.trailing, isCompact ? 44 : 72)
                    .padding(.top, isCompact ? 36 : 60)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

                if isShowingCredits {
                    CreditsView(onBack: { isShowingCredits = false })
                }
            }
        }
        .confirmationDialog(
            "Reset all fishing progress?",
            isPresented: $isConfirmingReset
        ) {
            Button("Reset Progress", role: .destructive, action: onResetProgression)
        } message: {
            Text("Unlocked levels and catch counts will be erased, and the tutorial will play again. This can't be undone.")
        }
    }

    private var backgroundImage: some View {
        ZStack {
            Color.clear
                .overlay {
                    bundleImage("main_menu_bg")
                        .resizable()
                        .scaledToFill()
                }
                .clipped()

            LinearGradient(
                stops: [
                    .init(color: Self.deepWater.opacity(0.6), location: 0),
                    .init(color: Self.deepWater.opacity(0.5), location: 0.36),
                    .init(color: Self.deepWater.opacity(0), location: 0.6),
                ],
                startPoint: .leading,
                endPoint: .trailing
            )
        }
        .ignoresSafeArea()
    }

    // MARK: Prompt

    private func prompt(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let calibrationLabel {
                Text(calibrationLabel)
                    .font(.fredoka(isCompact ? 15 : 17))
                    .foregroundStyle(Self.cream.opacity(0.9))
            }

            Text(headline)
                .font(.fredokaBold(isCompact ? 28 : 40))
                .foregroundStyle(Self.cream)
                .fixedSize(horizontal: false, vertical: true)
                .shadow(color: .black.opacity(0.35), radius: 6, y: 2)

            if let hint {
                Text(hint)
                    .font(.fredoka(isCompact ? 16 : 18))
                    .foregroundStyle(Self.cream.opacity(0.9))
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !rodChoices.isEmpty {
                RodPickerView(rods: rodChoices, onChoose: onChooseRod)
                    .padding(.top, 8)
            } else if !isRodReady {
                Button("Retry Connection", action: onRetryConnection)
                    .buttonStyle(PrimaryPillButtonStyle())
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: isCompact ? 400 : 540, alignment: .leading)
    }

    private var calibrationLabel: String? {
        guard isCalibrating, let progress = calibrationStep.guidanceProgress else { return nil }
        return "Calibrating \u{00B7} \(progress)"
    }

    private var headline: String {
        if isCalibrating { return calibrationStep.guidanceHeadline }
        if !rodChoices.isEmpty { return "Which Rod is yours?" }
        switch connectionState {
        case .idle, .searching: return "Open the Rod app on your iPhone"
        case .connecting: return "Linking up with your Rod"
        case .ready, .streaming: return "Press \u{201C}Start Fishing\u{201D} on your Rod"
        case .disconnected: return "Reopen the Rod app on your iPhone"
        case .failed: return "Couldn\u{2019}t reach your Rod"
        }
    }

    private var hint: String? {
        if isCalibrating { return calibrationStep.guidanceInstruction }
        if !rodChoices.isEmpty {
            return "Pick the number shown on your iPhone. Not listed? Open the Rod app on it."
        }
        switch connectionState {
        case .idle, .searching: return "It connects by itself. Keep it nearby with Bluetooth on."
        case .connecting, .ready, .streaming: return nil
        case .disconnected: return "It should reconnect on its own. If it doesn\u{2019}t, retry below."
        case .failed: return "Check that Bluetooth is on for both devices, then retry."
        }
    }

    // MARK: Menu and footer

    private var menu: some View {
        VStack(alignment: .leading, spacing: 4) {
            MenuItem(title: "How to Play", action: onShowOnboarding)
            MenuItem(title: "Credits") { isShowingCredits = true }
        }
        .padding(.leading, -MenuItem.horizontalPadding)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if hasPairedDevice {
                Button("Change Rod", action: onForgetDevice)
                    .buttonStyle(FooterLinkButtonStyle())
                Text("\u{00B7}").foregroundStyle(Self.cream.opacity(0.4))
            }
            Button("Reset Progress", role: .destructive) { isConfirmingReset = true }
                .buttonStyle(FooterLinkButtonStyle())
        }
        .font(.fredoka(13))
    }
}

// MARK: - Components

private struct MenuItem: View {
    static let horizontalPadding: CGFloat = 14

    let title: String
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.fredokaBold(24))
                .foregroundStyle(isHovered ? MainMenuView.ink : MainMenuView.cream)
                .padding(.horizontal, Self.horizontalPadding)
                .padding(.vertical, 7)
                .frame(width: 240, alignment: .leading)
                .background(
                    MainMenuView.cream.opacity(isHovered ? 1 : 0),
                    in: RoundedRectangle(cornerRadius: 10)
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.12), value: isHovered)
    }
}

private struct FooterLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        FooterLink(configuration: configuration)
    }

    private struct FooterLink: View {
        let configuration: ButtonStyleConfiguration
        @State private var isHovered = false

        var body: some View {
            configuration.label
                .foregroundStyle(
                    isHovered
                        ? Color(red: 1, green: 0.6, blue: 0.5)
                        : MainMenuView.cream.opacity(configuration.isPressed ? 0.6 : 1)
                )
                .underline(isHovered)
                .onHover { isHovered = $0 }
        }
    }
}
