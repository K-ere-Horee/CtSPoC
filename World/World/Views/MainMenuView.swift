//
//  MainMenuView.swift
//  World
//
//  Created by Calzy Akmal Indyramdhani on 19/07/26.
//

import Shared
import SwiftUI

/// World's Main Menu, per `GAMEPLAY_ARCHITECTURE_V1.md`: the entry point before Connect ->
/// Calibration -> Ready. A solid, opaque screen (not a translucent overlay) — the RealityKit
/// scene keeps loading/connecting underneath it, but the player shouldn't see gameplay peeking
/// through a title screen.
///
/// No session-control button here (ADR-038): the session start/end boundary is owned entirely by
/// Rod's own "Start Fishing"/"End Fishing" button — this screen only reflects status. Leaving is
/// driven by `WorldViewModel` reacting to `RodState.isFishing` flipping true, not by anything
/// tapped here. The controls this screen does own — "Forget Device" (device pairing) and "Reset
/// Progress" (tier-unlock progression) — are both unrelated to the fishing session boundary.
///
/// **Layout (title-screen redesign, supersedes ADR-081's centered stack).** The illustration is
/// the hero: a tiny angler on a dock, seen from above, with Scott's giant shadow passing under him.
/// Both sit in the right 60%, so every control lives in a left column over plain water instead of
/// a centered stack covering the art.
/// Because the real "start" action happens on Rod, the screen's primary element is a console-style
/// prompt that tells the player what to do next on their phone (or how to get connected), not a
/// button. "How to Play"/"Credits" are a quiet left-aligned text menu with a cream hover bar;
/// "Forget Device"/"Reset Progress" drop to a muted footer, and Reset asks for confirmation since
/// it erases tier progress. All type is Fredoka (`Theme`), matching the logo and the rest of the
/// HUD instead of system rounded.
///
/// **Credits (ADR-087).** Ownership of showing/dismissing it is purely local `@State` here (a
/// full-screen `.overlay`, not a new `WorldViewModel.Screen` case), since Credits has no bearing
/// on session/gameplay state, unlike every case that enum already models.
struct MainMenuView: View {
    let connectionState: ConnectionState
    let pairedDeviceName: String?
    let hasPairedDevice: Bool
    let calibrationStep: CalibrationStep
    let onForgetDevice: () -> Void
    let onResetProgression: () -> Void
    let onRetryConnection: () -> Void
    let onShowOnboarding: () -> Void

    @State private var isShowingCredits = false
    @State private var isConfirmingReset = false

    fileprivate static let cream = Color(red: 0.96, green: 0.92, blue: 0.84)
    fileprivate static let ink = Color(red: 0.16, green: 0.12, blue: 0.09)
    /// A deeper shade of the illustration's own teal, so the legibility gradient reads as deeper
    /// water rather than a black box laid over it.
    private static let deepWater = Color(red: 0.05, green: 0.23, blue: 0.27)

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

    /// Fills the window at its own aspect ratio — the previous bare `.resizable()` stretched the
    /// art to whatever the fullscreen display was. The left-to-center gradient is there for the small
    /// text: cream on the untouched water is only about 4.2:1, below the 4.5:1 that size needs.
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

    /// The screen's primary element: the next thing the player does on their Rod, phrased for
    /// where they actually are — connecting, calibrating (ADR-064's live step guidance, same copy
    /// as `CalibrationGuidanceView`), or ready — with the one recovery action (Retry) only when
    /// the link is down. The headline is always an action, never a status.
    private func prompt(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                statusIndicator
                Text(statusLabel)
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

            if !isRodReady {
                Button("Retry Connection", action: onRetryConnection)
                    .buttonStyle(PrimaryPillButtonStyle())
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: isCompact ? 400 : 540, alignment: .leading)
    }

    @ViewBuilder
    private var statusIndicator: some View {
        switch connectionState {
        case .ready, .streaming:
            Circle().fill(Color(red: 0.45, green: 0.85, blue: 0.5)).frame(width: 9, height: 9)
        case .disconnected, .failed:
            Circle().fill(Color(red: 0.95, green: 0.5, blue: 0.4)).frame(width: 9, height: 9)
        case .idle, .searching, .connecting:
            SearchingSpinner()
        }
    }

    private var statusLabel: String {
        if isCalibrating, let progress = calibrationStep.guidanceProgress {
            return "Calibrating \u{00B7} \(progress) \u{00B7} \(calibrationStep.guidanceName)"
        }
        switch connectionState {
        case .idle, .searching: return "Searching for Rod\u{2026}"
        case .connecting: return "Connecting to Rod\u{2026}"
        case .ready, .streaming: return "Rod connected"
        case .disconnected: return "Rod disconnected"
        case .failed: return "Connection failed"
        }
    }

    private var headline: String {
        if isCalibrating, let button = calibrationStep.rodCaptureButtonLabel {
            return "Press \u{201C}\(button)\u{201D} on your Rod"
        }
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
        switch connectionState {
        case .idle, .searching: return "Keep it nearby with Bluetooth on."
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
        // Optical alignment: the hover bar's inner padding would otherwise indent the item text
        // past the logo and prompt edge above it.
        .padding(.leading, -MenuItem.horizontalPadding)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            if hasPairedDevice {
                Text("Paired with \(pairedDeviceName ?? "Rod")")
                    .foregroundStyle(Self.cream.opacity(0.85))
                Button("Forget Device", role: .destructive, action: onForgetDevice)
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

/// A title-screen menu entry: plain cream Fredoka text at rest, inverted onto a cream bar on hover
/// so the pointer always has one clear "selected" row — the classic game-menu cursor, instead of
/// every option being a heavy card competing with the prompt above.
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

/// The single filled button on the screen, used only for the connection-recovery action — when
/// it's visible it's the one thing the player can do on this Mac to make progress.
private struct PrimaryPillButtonStyle: ButtonStyle {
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

/// Low-emphasis destructive links for the footer: muted until hovered, so rare actions stay
/// findable without shouting red on the title screen.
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
