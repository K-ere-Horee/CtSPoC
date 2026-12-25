//
//  ContentView.swift
//  Rod
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import Foundation
import Shared
import SwiftUI

struct ContentView: View {
    @ObservedObject
    var viewModel: RodViewModel

    @State private var showDeveloperDetails = false
    @State private var showFishPreview = false

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    private var isReelFightActive: Bool {
        viewModel.hookPhase == .practice ? viewModel.action == .reeling : viewModel.hookPhase.isFight
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                Spacer()

                VStack(spacing: 8) {
                    Text("Catch the Scott")
                        .font(.largeTitle.bold())
                    Text("\(viewModel.rodName) \u{00B7} \(connectionLabel)")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white.opacity(0.9))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(Self.panelColor, in: Capsule())
                        .overlay(Capsule().stroke(.white, lineWidth: 1.5))
                    if !isConnected {
                        Text(connectionHint)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 40)
                            .padding(.top, 4)
                    }
                }

                if viewModel.isTutorialActive, viewModel.tutorialStepIndex == 0 {
                    tutorialControls
                        .padding(.horizontal, 32)
                }

                if viewModel.calibrationStep == .complete {
                    fishingButton
                        .padding(.horizontal, 32)

                    if viewModel.hookPhase == .practice {
                        readyButton
                            .padding(.horizontal, 32)
                    } else if viewModel.isFishing {
                        startCastingButton
                            .padding(.horizontal, 32)
                        if viewModel.hookPhase == .idle, !viewModel.isTutorialActive {
                            Button("Practice Reeling", action: viewModel.practiceReeling)
                        }
                    }

                    if isConnected, !viewModel.isTutorialActive, !viewModel.isCastingArmed,
                        viewModel.hookPhase == .idle || viewModel.hookPhase == .result {
                        Button(
                            viewModel.isFishLogOpen ? "Close Fish Log" : "Fish Log", systemImage: "list.bullet",
                            action: viewModel.toggleFishLog
                        )
                    }
                } else {
                    CalibrationControls(
                        step: viewModel.calibrationStep,
                        canStart: viewModel.hasMotionSample && viewModel.hookPhase == .idle,
                        onStart: viewModel.startCalibration,
                        onCancel: viewModel.cancelCalibration
                    )
                    .padding(.horizontal, 32)
                }

                if let lastError = viewModel.lastError {
                    Text(lastError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 40)
                }

                Spacer()

                /*
                DisclosureGroup("Developer Details", isExpanded: $showDeveloperDetails) {
                    developerDetails
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
                 */
            }
            .allowsHitTesting(!isReelFightActive)
            .navigationTitle("Controller")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showFishPreview = true
                    } label: {
                        Image(systemName: "fish")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Recalibrate", systemImage: "scope", action: viewModel.startCalibration)
                    .disabled(!viewModel.hasMotionSample || viewModel.hookPhase != .idle || viewModel.calibrationStep != .complete)
                }
            }
        }
        .fullScreenCover(isPresented: $showFishPreview) {
            FishPreviewView()
        }
        .onAppear {
            // Or iOS locks the phone mid-game and drops the connection.
            UIApplication.shared.isIdleTimerDisabled = true
            viewModel.start()
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            viewModel.stop()
        }
    }

    private var isConnected: Bool {
        viewModel.connectionState == .ready || viewModel.connectionState == .streaming
    }

    private var connectionLabel: String {
        switch viewModel.connectionState {
        case .ready, .streaming: "Connected"
        case .failed: "Bluetooth unavailable"
        case .idle, .searching, .connecting, .disconnected: "Looking for Mac"
        }
    }

    private var connectionHint: String {
        viewModel.connectionState == .failed
            ? "Turn on Bluetooth and allow it for this app in Settings."
            : "Open Catch the Scott on your Mac. It connects by itself; if it asks, pick \(viewModel.rodName)."
    }

    @ViewBuilder
    private var fishingButton: some View {
        if viewModel.isFishing {
            Button {
                viewModel.endFishing()
            } label: {
                Label("End Fishing", systemImage: "stop.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        } else {
            Button {
                viewModel.startFishing()
            } label: {
                Label("Start Fishing", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
    }

    private var tutorialControls: some View {
        VStack(spacing: 10) {
            Text("Tutorial \u{2022} Step \(viewModel.tutorialStepIndex + 1) of \(viewModel.tutorialStepCount)")
                .font(.caption.bold())
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button {
                    viewModel.skipTutorial()
                } label: {
                    Label("Skip Intro", systemImage: "forward.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)

                Button {
                    viewModel.advanceTutorial()
                } label: {
                    Label("Next", systemImage: "arrow.right")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
            }
        }
    }

    private var readyButton: some View {
        Button {
            viewModel.finishPractice()
        } label: {
            Label("I\u{2019}m Ready", systemImage: "checkmark")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var startCastingButton: some View {
        Button {
            viewModel.startCasting()
        } label: {
            Label(viewModel.isCastingArmed ? "Casting Armed\u{2026}" : "Start Casting", systemImage: "arrow.up.forward")
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .disabled(
            (viewModel.hookPhase != .idle && viewModel.hookPhase != .result)
                || viewModel.isCastingArmed
                || viewModel.calibrationStep != .complete
        )
    }

    private var developerDetails: some View {
        VStack(alignment: .leading, spacing: 16) {
            Group {
                Text("Connection").font(.caption.bold()).foregroundStyle(.secondary)
                statusRow("Transport", value: viewModel.connectionState.rawValue)
                statusRow("Nearby Interaction", value: viewModel.spatialStatus.rawValue)
                statusRow("Motion", value: viewModel.motionAvailable ? "available" : "unavailable")
                statusRow("Pose", value: viewModel.isPoseValid ? "valid" : "invalid")
                statusRow("Motion Phase", value: viewModel.motionPhase.rawValue)
                statusRow("Hook Phase", value: viewModel.hookPhase.rawValue)
                statusRow("Fishing", value: viewModel.isFishing ? "active" : "inactive")
                statusRow("Name", value: viewModel.rodName)
            }

            Group {
                Text("Calibration").font(.caption.bold()).foregroundStyle(.secondary)
                statusRow("Step", value: viewModel.calibrationStep.rawValue)
            }

            Group {
                Text("Rod State").font(.caption.bold()).foregroundStyle(.secondary)
                valueRow("Action", value: viewModel.action.rawValue)
                valueRow("Reel Speed", value: format(viewModel.reelSpeed))
                valueRow(
                    "Reel Calibration Range",
                    value: "\(format(viewModel.reelCalibrationRange.min)) - \(format(viewModel.reelCalibrationRange.max)) rad/s"
                )
                valueRow("Distance", value: format(viewModel.rodState.distance, suffix: " m"))
                valueRow("Direction", value: formatDirection(viewModel.rodState))
                valueRow("Pitch", value: format(viewModel.rodState.pitch))
                valueRow("Roll", value: format(viewModel.rodState.roll))
                valueRow("Yaw", value: format(viewModel.rodState.yaw))
                valueRow("Acceleration Z", value: format(viewModel.motionAccelerationZ))
                valueRow("Rotation Rate", value: format(viewModel.motionRotationRate))
                valueRow("Timestamp", value: String(format: "%.3f", viewModel.rodState.timestamp))
            }

            Group {
                Text("Cast/Reel Classifier").font(.caption.bold()).foregroundStyle(.secondary)
                MotionDebugView(recorder: viewModel.debugRecorder)
            }
        }
        .padding(.top, 8)
    }

    private func statusRow(_ title: String, value: String) -> some View {
        LabeledContent(title, value: value.capitalized)
            .font(.caption)
    }

    private func valueRow(_ title: String, value: String) -> some View {
        LabeledContent(title, value: value)
            .font(.caption)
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
}
