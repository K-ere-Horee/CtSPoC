//
//  ContentView.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import RealityKit
import Shared
import SwiftUI

struct ContentView: View {
    @StateObject private var viewModel: WorldViewModel
    @ObservedObject private var fishFight: FishFightController

    init() {
        let viewModel = WorldViewModel(transport: TransportHost())
        _viewModel = StateObject(wrappedValue: viewModel)
        _fishFight = ObservedObject(wrappedValue: viewModel.fishFight)
    }

    var body: some View {
        ZStack {
            content

            if viewModel.screen == .loading {
                LoadingScreenView()
            }

            if viewModel.screen == .onboarding {
                OnboardingView(onComplete: viewModel.completeOnboarding)
            }

            if viewModel.screen == .mainMenu {
                MainMenuView(
                    connectionState: viewModel.connectionState,
                    rodChoices: viewModel.rodChoices,
                    pairedDeviceName: viewModel.pairedDeviceName,
                    hasPairedDevice: viewModel.hasPairedDevice,
                    calibrationStep: viewModel.rodState.calibrationStep,
                    onChooseRod: viewModel.connect(to:),
                    onForgetDevice: viewModel.forgetPairedDevice,
                    onResetProgression: viewModel.resetProgression,
                    onRetryConnection: viewModel.retryConnection,
                    onShowOnboarding: viewModel.showOnboarding
                )
            }

            if viewModel.screen == .playing, viewModel.hookPhase == .idle,
                viewModel.rodState.calibrationStep != .complete {
                recalibrationOverlay
            }

            if viewModel.screen == .playing, viewModel.isShowingCatchCutscene {
                CatchCutsceneView()
            }

            if viewModel.screen == .playing, viewModel.hookPhase == .result,
                !viewModel.isShowingCatchCutscene, let result = fishFight.lastCatchResult {
                ResultView(
                    result: result,
                    progress: speciesProgressEntries.first { $0.id == result.speciesID }
                )
            }

            if viewModel.isShowingFishLog, viewModel.screen == .playing || viewModel.screen == .mainMenu,
                !viewModel.isShowingCatchCutscene {
                FishLogView(
                    entries: speciesProgressEntries,
                    level: fishFight.level,
                    lastCatch: fishFight.lastCatchResult
                )
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: viewModel.isShowingFishLog)
    }

    private var recalibrationOverlay: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            CalibrationGuidanceView(step: viewModel.rodState.calibrationStep)
                .shadow(radius: 24)
        }
    }

    private var content: some View {
        GeometryReader { geometry in
            ZStack {
                RealityView { content in
                    content.camera = .virtual
                    let rod = await viewModel.makeSceneEntity()
                    content.add(rod)
                    viewModel.attachFrameLoop(to: content)
                    await viewModel.sceneDidFinishLoading()
                }
                .ignoresSafeArea()

                ReelMomentView(strength: Double(fishFight.rhythm?.reelCue ?? 0))

                Group {
                    VStack(alignment: .leading) {
                        Spacer()
                        statusBox
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
                .opacity(viewModel.hookPhase == .result || viewModel.hookPhase == .practice ? 0 : 1)
                .animation(.easeOut(duration: 0.2), value: viewModel.hookPhase)

                if let practice = viewModel.practice {
                    ReelPracticeView(practice: practice)
                        .padding()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }

                // MARK: - Debug purpose only. Can ignore
                /*
                GroupBox("Controller State") {
                    Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                        row("State", viewModel.connectionState.rawValue)
                        row("Action", viewModel.rodState.action.rawValue)
                        row("Hook", viewModel.hookPhase.rawValue)
                        row("Reel Speed", format(viewModel.rodState.reelSpeed))
                        row("Distance", format(viewModel.rodState.distance, suffix: " m"))
                        row("Last Cast Distance", String(format: "%.2f m", fishFight.lastCastDistance))
                        row("Direction", formatDirection(viewModel.rodState))
                        row("Pitch", format(viewModel.rodState.pitch))
                        row("Roll", format(viewModel.rodState.roll))
                        row("Yaw", format(viewModel.rodState.yaw))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                GroupBox("Cast Direction Debug") {
                    Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 8) {
                        row("Player Facing", formatXZ(viewModel.debugPlayerFacingCoordinate))
                        row("Cast Landed", formatXZ(viewModel.debugCastLandingCoordinate))
                        row("Raw Aim Angle", formatDegrees(viewModel.debugRawAimDegrees))
                        row("Corrected Aim Angle", formatDegrees(viewModel.debugCorrectedAimDegrees))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                */

                Group {
                    VStack {
                        if viewModel.screen == .playing, viewModel.isShowingTutorial, fishFight.rhythm?.phase != .buffer {
                            TutorialView(stepIndex: viewModel.tutorialStepIndex)
                        }

                        CastMeterView(
                            castSolution: viewModel.rodState.castSolution,
                            power: viewModel.rodState.castPower,
                            phase: viewModel.rodState.motionPhase,
                            holdDuration: viewModel.rodState.castHoldDuration,
                            zoneBoundaryPowers: viewModel.castZoneBoundaryPowers
                        )
                        .frame(width: geometry.size.width * 0.4)
                        .padding(.top, 24)
                        .opacity(viewModel.hookPhase == .result ? 0 : 1)

                        LineTensionView(
                            isFighting: fishFight.hasFishOnHook && fishFight.rhythm?.phase != .buffer,
                            tension: fishFight.lineTension
                        )
                        .frame(width: geometry.size.width * 0.4)
                        .padding(.top, 24)

                        if let practice = viewModel.practice {
                            ReelPracticeOutcomeView(practice: practice)
                        }

                        Spacer()
                    }
                    .padding(.top, 32)
                    .frame(maxWidth: .infinity)
                    .animation(.spring(duration: 0.35, bounce: 0.4), value: fishFight.rhythm?.phase)

                    BiteAlertView(
                        isActive: fishFight.isBiteWindowActive,
                        progress: fishFight.biteWindowProgress
                    )

                    if let lastError = viewModel.lastError {
                        VStack {
                            Spacer()

                            HStack {
                                Text(lastError)
                                    .foregroundStyle(.red)
                                    .frame(width: geometry.size.width * 0.4, alignment: .leading)

                                Spacer()
                            }
                        }
                        .padding()
                    }
                }
                .opacity(viewModel.isShowingCatchCutscene ? 0 : 1)
                .animation(.easeOut(duration: 0.2), value: viewModel.isShowingCatchCutscene)
            }
        }
        .onAppear { viewModel.start() }
        .onDisappear { viewModel.stop() }
    }

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    private var speciesProgressEntries: [SpeciesProgressEntry] {
        FishCatalog.all.map { species in
            SpeciesProgressEntry(
                id: species.id,
                name: species.name,
                tier: species.tier,
                caught: fishFight.catchCount(forSpeciesID: species.id),
                target: species.catchTarget,
                bestWeight: fishFight.bestWeight(forSpeciesID: species.id),
                isUnlocked: fishFight.isUnlocked(species.tier)
            )
        }
    }

    private var statusBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(String(format: "%.0f FPS", viewModel.fps))
                .font(.caption.monospacedDigit())
                .fontWeight(.semibold)
                .foregroundStyle(viewModel.fps >= 50 ? .green : viewModel.fps >= 30 ? .yellow : .red)

            Text(viewModel.connectionState.rawValue.capitalized)
                .font(.caption2)
                .foregroundStyle(viewModel.connectionState == .streaming ? .green : .white.opacity(0.6))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Self.panelColor, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white, lineWidth: 2))
    }

    private func row(_ title: String, _ value: String) -> some View {
        GridRow {
            Text(title).foregroundStyle(.secondary)
            Text(value)
        }
    }

    private func format(_ value: Double) -> String {
        String(format: "%.3f", value)
    }

    private func format(_ value: Float) -> String {
        String(format: "%.3f", value)
    }

    private func format(_ value: Float?, suffix: String = "") -> String {
        guard let value else { return "--" }
        return String(format: "%.3f%@", value, suffix)
    }

    private func formatDirection(_ state: RodState) -> String {
        guard let x = state.directionX, let y = state.directionY, let z = state.directionZ else { return "--" }
        return String(format: "%.2f, %.2f, %.2f", x, y, z)
    }

    private func formatXZ(_ point: SIMD3<Float>?) -> String {
        guard let point else { return "--" }
        return String(format: "(%.2f, %.2f)", point.x, point.z)
    }

    private func formatDegrees(_ degrees: Float?) -> String {
        guard let degrees else { return "--" }
        return String(format: "%.1f°", degrees)
    }
}
