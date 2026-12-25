//
//  RodViewModel.swift
//  Rod
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import SwiftUI
import Shared
import Combine

@MainActor
final class RodViewModel: ObservableObject {

    @Published private(set) var rodState = RodState()
    @Published private(set) var connectionState: ConnectionState = .idle
    @Published private(set) var spatialStatus: SpatialStatus = .unavailable
    @Published private(set) var motionAvailable = false
    @Published private(set) var hasMotionSample = false
    @Published private(set) var action: RodAction = .idle
    @Published private(set) var reelSpeed: Float = 0
    @Published private(set) var motionPhase: RodMotionPhase = .invalid
    @Published private(set) var isPoseValid = false
    @Published private(set) var hookPhase: HookPhase = .idle
    @Published private(set) var motionAccelerationZ: Double = 0
    @Published private(set) var motionRotationRate: Double = 0
    @Published private(set) var lastError: String?
    @Published private(set) var calibrationStep: CalibrationStep = .notStarted
    @Published private(set) var isFishing = false
    @Published private(set) var isCastingArmed = false
    @Published private(set) var isFishLogOpen = false
    @Published private(set) var isTutorialActive = false
    @Published private(set) var tutorialStepIndex = 0
    @Published private(set) var tutorialStepCount = 0
    /// True for one published state only.
    @Published private(set) var tutorialAdvanceRequested = false
    @Published private(set) var tutorialSkipRequested = false

    var reelCalibrationRange: (min: Double, max: Double) {
        (motionInterpreter.profile.reelRotationRate, motionInterpreter.profile.reelFullRotationRate)
    }

    private let motionManager: MotionManager
    private let motionInterpreter: RodMotionInterpreter
    private let spatialManager: NearbyInteractionManager
    private let transport: TransportClient
    private let fishingHaptics: FishingHaptics
    private let castResolver = CastResolver()
    private let castMeterConfig = CastMeterConfig()

    private var motion = MotionSample(
        timestamp: 0,
        pitch: 0,
        roll: 0,
            yaw: 0,
            accelerationZ: 0,
        rotationRateMagnitude: 0
    )
    private var pose = RodMotionPose(pitch: 0, roll: 2, yaw: 0)
    private var orientation = RodOrientation.identity
    private var spatial = SpatialState()
    private var hasStarted = false
    private var wasFlicking = false
    private var lastFlickSentAt = Date.distantPast
    private var calibrator = MotionCalibrator()
    private var profileBeforeCalibration: MotionProfile?
    /// CoreMotion's yaw zero changes every session.
    private var isYawStale = true
    /// Drops states while one is still sending.
    private var isSendingState = false

    private static let motionProfileKey = "rod.motionProfile"
    /// Keeps one flick's follow-through from counting twice.
    private static let flickCooldown: TimeInterval = 0.4

    let debugRecorder = MotionDebugRecorder()

    init(
        motionManager: MotionManager,
        motionInterpreter: RodMotionInterpreter,
        spatialManager: NearbyInteractionManager,
        transport: TransportClient,
        fishingHaptics: FishingHaptics
    ) {
        self.motionManager = motionManager
        if let storedProfile = Self.loadMotionProfile() {
            motionInterpreter.updateProfile(storedProfile)
            calibrationStep = storedProfile.isComplete ? .complete : .notStarted
        }
        self.motionInterpreter = motionInterpreter
        self.spatialManager = spatialManager
        self.transport = transport
        self.fishingHaptics = fishingHaptics
        motionAvailable = motionManager.isAvailable

        motionManager.onUpdate = { [weak self] sample in
            Task { @MainActor in
                self?.motion = sample
                self?.hasMotionSample = true
                self?.updateCalibration()
                #if DEBUG
                print("Rod onUpdate")
                #endif
                self?.updateAction()
                #if DEBUG
                print("Entered updateAction")
                #endif
                self?.publishState()
            }
        }
        spatialManager.onSpatialUpdate = { [weak self] state in
            Task { @MainActor in
                self?.spatial = state
                self?.publishState()
            }
        }
        spatialManager.onStatusChange = { [weak self] status in
            Task { @MainActor in self?.spatialStatus = status }
        }
        spatialManager.onDiscoveryToken = { [weak self] data in
            Task { @MainActor in await self?.send(.discoveryToken(data)) }
        }
        transport.onStateChange = { [weak self] state in
            Task { @MainActor in
                self?.connectionState = state
                if state != .ready, state != .streaming { self?.isFishLogOpen = false }
                if state == .ready {
                    self?.lastError = nil
                    self?.startSpatialSession()
                }
            }
        }
        transport.onMessage = { [weak self] message in
            Task { @MainActor in self?.handle(message) }
        }
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        debugRecorder.start()
        isYawStale = true
        motionManager.start()
        #if DEBUG
        print("Motion Update, sample count: \(debugRecorder.sampleCount)")
        #endif
        Task {
            do {
                try await transport.connect()
            } catch {
                lastError = error.localizedDescription
                connectionState = .failed
            }
        }
    }

    func stop() {
        motionManager.stop()
        transport.disconnect()
        hasStarted = false
    }

    var rodName: String { transport.rodName }

    func startFishing() {
        guard calibrationStep == .complete else { return }
        if isYawStale {
            motionInterpreter.recenterYaw(on: motion.yaw)
            isYawStale = false
        }
        closeFishLog()
        isFishing = true
    }

    func endFishing() {
        closeFishLog()
        isFishing = false
        isCastingArmed = false
    }

    func startCasting() {
        guard isFishing, hookPhase == .idle || hookPhase == .result, !isCastingArmed else { return }
        closeFishLog()
        isCastingArmed = true
    }

    func practiceReeling() {
        guard isFishing, hookPhase == .idle else { return }
        closeFishLog()
        isCastingArmed = false
        Task { await send(.fishingEvent(.practiceRequested)) }
    }

    func finishPractice() {
        guard hookPhase == .practice else { return }
        Task { await send(.fishingEvent(.practiceFinished)) }
    }

    func toggleFishLog() {
        guard !isFishLogOpen else { return closeFishLog() }
        guard hookPhase == .idle || hookPhase == .result, !isCastingArmed else { return }
        isFishLogOpen = true
        Task { await send(.fishingEvent(.fishLogOpened)) }
    }

    private func closeFishLog() {
        guard isFishLogOpen else { return }
        isFishLogOpen = false
        Task { await send(.fishingEvent(.fishLogClosed)) }
    }

    func advanceTutorial() {
        guard isTutorialActive else { return }
        tutorialAdvanceRequested = true
        publishState()
        tutorialAdvanceRequested = false
    }

    func skipTutorial() {
        guard isTutorialActive else { return }
        tutorialSkipRequested = true
        publishState()
        tutorialSkipRequested = false
    }

    func startCalibration() {
        guard hasMotionSample, hookPhase == .idle, !calibrationStep.isInProgress else { return }
        profileBeforeCalibration = motionInterpreter.profile.isComplete ? motionInterpreter.profile : nil
        motionInterpreter.profile.isComplete = false
        closeFishLog()
        isCastingArmed = false
        calibrator.start()
        calibrationStep = calibrator.step
    }

    func cancelCalibration() {
        guard calibrationStep.isInProgress else { return }
        motionInterpreter.updateProfile(profileBeforeCalibration ?? MotionProfile())
        calibrationStep = profileBeforeCalibration == nil ? .notStarted : .complete
    }

    private func updateCalibration() {
        guard calibrationStep.isInProgress, calibrator.add(motionInput) else { return }
        calibrationStep = calibrator.step
        fishingHaptics.calibrationAdvanced(to: calibrationStep)
        if calibrationStep == .complete {
            motionInterpreter.updateProfile(calibrator.profile)
            Self.saveMotionProfile(calibrator.profile)
            isYawStale = false
        } else {
            motionInterpreter.setIdlePose(calibrator.profile.idlePose)
        }
    }

    private func startSpatialSession() {
        spatialManager.start()
    }

    private func handle(_ message: NetworkMessage) {
        switch message {
        case let .discoveryToken(data):
            spatialManager.handleDiscoveryToken(data)
        case let .fishingEvent(event):
            fishingHaptics.handle(event)
        case let .tutorialState(isActive, stepIndex, stepCount):
            isTutorialActive = isActive
            tutorialStepIndex = stepIndex
            tutorialStepCount = stepCount
        case let .hookPhase(phase):
            hookPhase = phase
            // `.result` may keep an armed cast: World dismisses it on seeing one.
            if phase != .idle, phase != .result {
                isCastingArmed = false
            }
            if phase != .hookInWater {
                fishingHaptics.stopInterest()
                fishingHaptics.stopBiteAlert()
            }
            if !phase.isFight {
                fishingHaptics.stopFight()
            }
            if phase == .idle {
                rodState = RodState(
                    spatial: spatial,
                    pitch: pose.pitch,
                    roll: pose.roll,
                    yaw: pose.yaw,
                    orientation: orientation,
                    action: action,
                    reelSpeed: reelSpeed,
                    castSolution: nil,
                    isFishing: isFishing,
                    isCastingArmed: isCastingArmed,
                    calibrationStep: calibrationStep,
                    tutorialAdvanceRequested: tutorialAdvanceRequested,
                    tutorialSkipRequested: tutorialSkipRequested
                )
                publishState()
            }
        case .state:
            break
        case let .caughtSpecies(ids):
            CaughtSpeciesStore().replace(with: ids)
        }
    }

    private func publishState() {
        rodState = RodState(
            spatial: spatial,
            pitch: pose.pitch,
            roll: pose.roll,
            yaw: pose.yaw,
            orientation: orientation,
            action: action,
            reelSpeed: reelSpeed,
            castSolution: rodState.castSolution,
            motionPhase: rodState.motionPhase,
            castPower: rodState.castPower,
            castHoldDuration: rodState.castHoldDuration,
            isFishing: isFishing,
            isCastingArmed: isCastingArmed,
            calibrationStep: calibrationStep,
            tutorialAdvanceRequested: tutorialAdvanceRequested,
            tutorialSkipRequested: tutorialSkipRequested
        )
        guard connectionState == .ready || connectionState == .streaming else { return }
        connectionState = .streaming

        guard !isSendingState else { return }
        isSendingState = true
        let stateToSend = rodState
        Task {
            await send(.state(stateToSend))
            isSendingState = false
        }
    }

    private func updateAction() {
        let previousAction = action
        motionAccelerationZ = motion.accelerationZ
        motionRotationRate = motion.rotationRateMagnitude
        let interpretation = motionInterpreter.interpret(motionInput, isCastingArmed: isCastingArmed)
        debugRecorder.append(
            MotionDebugSample(
                input: motionInput,
                interpretation: interpretation,
                decision: interpretation.debug
            )
        )
        pose = interpretation.pose
        orientation = interpretation.orientation
        let resolvedCastSolution: CastSolution?
        if let snapshot = interpretation.castSnapshot {
            let resolved = castResolver.resolve(snapshot)
            resolvedCastSolution = resolved.with(distance: castMeterConfig.distance(for: resolved.power))
            isCastingArmed = false
        } else {
            resolvedCastSolution = rodState.castSolution
        }
        
        action = !isFishing
            ? .idle
            : interpretation.action == .casting && !hookPhase.allowsCasting
            ? .idle
            : interpretation.action == .reeling && !hookPhase.allowsReeling
            ? .idle
            : interpretation.action
        reelSpeed = interpretation.reelSpeed
        motionPhase = interpretation.phase
        isPoseValid = interpretation.isPoseValid
        rodState = RodState(
            spatial: spatial,
            pitch: pose.pitch,
            roll: pose.roll,
            yaw: pose.yaw,
            orientation: orientation,
            action: action,
            reelSpeed: reelSpeed,
            castSolution: resolvedCastSolution,
            motionPhase: motionPhase,
            castPower: interpretation.castPower,
            castHoldDuration: interpretation.castHoldDuration,
            isFishing: isFishing,
            isCastingArmed: isCastingArmed,
            calibrationStep: calibrationStep,
            tutorialAdvanceRequested: tutorialAdvanceRequested,
            tutorialSkipRequested: tutorialSkipRequested
        )

        if action == .casting, previousAction != .casting {
            fishingHaptics.handle(.cast)
        }
        if action == .reeling {
            fishingHaptics.reelTick(reelSpeed: reelSpeed)
        }
        fishingHaptics.interestPulse()
        fishingHaptics.fightPulse()
        fishingHaptics.biteAlertPulse()
        detectFlickGesture()
    }

    private func detectFlickGesture() {
        guard hookPhase == .hookInWater else {
            wasFlicking = false
            return
        }
        let profile = motionInterpreter.profile
        let isFlicking = motion.accelerationZ * profile.castAccelerationSign >= profile.castAcceleration
        if isFlicking, !wasFlicking, Date().timeIntervalSince(lastFlickSentAt) >= Self.flickCooldown {
            lastFlickSentAt = Date()
            Task { await send(.fishingEvent(.hookSet)) }
        }
        wasFlicking = isFlicking
    }

    private var motionInput: RodMotionInput {
        RodMotionInput(
            timestamp: motion.timestamp,
            pitch: motion.pitch,
            roll: motion.roll,
            yaw: motion.yaw,
            rotationRateMagnitude: motion.rotationRateMagnitude,
            accelerationZ: motion.accelerationZ
        )
    }

    private func send(_ message: NetworkMessage) async {
        do {
            try await transport.send(message)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private static func loadMotionProfile() -> MotionProfile? {
        guard let data = UserDefaults.standard.data(forKey: motionProfileKey) else { return nil }
        return try? JSONDecoder().decode(MotionProfile.self, from: data)
    }

    private static func saveMotionProfile(_ profile: MotionProfile) {
        guard let data = try? JSONEncoder().encode(profile) else { return }
        UserDefaults.standard.set(data, forKey: motionProfileKey)
    }
}
