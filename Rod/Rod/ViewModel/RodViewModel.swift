//
//  RodViewModel.swift
//  Rod
//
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
    /// Gates cast/reel gesture reporting. The player must explicitly
    /// "Start Fishing" (after calibrating) before physical motion is
    /// interpreted as gameplay intent; "End Fishing" clears it again.
    @Published private(set) var isFishing = false
    /// Gates whether `RodMotionInterpreter` treats a cast-classified pose as a real cast attempt.
    /// Set by the "Start Casting" button, not automatic — otherwise ordinary phone movement that
    /// happens to read closest to the calibrated `castPose` would silently start charging. Cleared
    /// automatically once a cast actually fires (`updateAction()`), whenever `hookPhase` leaves
    /// `.idle`/`.result` (ADR-061 — arming is also allowed from `.result`, see `startCasting()`),
    /// or on `endFishing()` — a stale arm can never survive past one cast attempt.
    @Published private(set) var isCastingArmed = false
    /// ADR-117: whether World is currently showing the tutorial overlay, and which step —
    /// mirrored from World's own `NetworkMessage.tutorialState` so Rod knows when to surface its
    /// "Next"/"Skip Tutorial" buttons instead of guessing from unrelated state.
    @Published private(set) var isTutorialActive = false
    @Published private(set) var tutorialStepIndex = 0
    @Published private(set) var tutorialStepCount = 0
    /// Momentary, mirrors `isCastingArmed`'s own shape but simpler: set true, published once via
    /// `publishState()`, then cleared immediately — there's no server round-trip to wait for like
    /// `isCastingArmed` has, since World just needs to see the single edge.
    @Published private(set) var tutorialAdvanceRequested = false
    @Published private(set) var tutorialSkipRequested = false

    /// Debug-only: the calibrated `reelSpeed` ramp's min/max rotation rate (`MotionCalibrator`'s
    /// `.reel` step), surfaced so a narrow calibrated range — the leading suspect for the
    /// "reel speed feels constant" report, see `CHECKPOINT.md`'s ADR-042 follow-up TODO — can be
    /// confirmed or ruled out from a live device during the next playtest instead of guessed at.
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
    /// Edge-detection state for `detectFlickGesture()` (ADR-078/088) — `true` while the last-seen
    /// sample was past the forward-flick threshold, so a sustained flick reports once, not every
    /// frame.
    private var wasFlicking = false
    /// When the last flick event was sent (ADR-091) — a single physical flick's follow-through
    /// (the hand/rod decelerating and settling afterward) can dip below the threshold and cross
    /// back above it again, reading as a *second*, distinct flick to the edge-detector above even
    /// though it's really the same motion. `detectFlickGesture()` enforces `flickCooldown` after
    /// any sent flick so a hook-set's own follow-through can't immediately also register as a
    /// fight-flick (reported directly as line tension dipping right at the start of a fight).
    private var lastFlickSentAt = Date.distantPast
    private var calibrator = MotionCalibrator()
    private var profileBeforeCalibration: MotionProfile?
    /// Whether the profile's headings are from an earlier session (`RodMotionInterpreter.recenterYaw`).
    private var isYawStale = true
    /// Guards against unbounded concurrent sends: `publishState()` fires on every motion sample
    /// (up to the CoreMotion update rate), and each one used to spawn its own unstructured `Task`
    /// with no backpressure — if a send was momentarily slow, tasks piled up and could finish out
    /// of step with real time, reading as input lag. Since only the newest state ever matters,
    /// drop a publish rather than queue it while a send is already in flight.
    private var isSendingState = false

    private static let motionProfileKey = "rod.motionProfile"
    /// Minimum seconds between two sent flick events (ADR-091) — long enough to cover one flick's
    /// own physical follow-through (the hand/rod decelerating and settling), short enough that a
    /// second, genuinely deliberate flick right after still gets through.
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

    /// What World calls this phone ("Rod 427"), so the player can match the two screens.
    var rodName: String { transport.rodName }

    func startFishing() {
        guard calibrationStep == .complete else { return }
        if isYawStale {
            motionInterpreter.recenterYaw(on: motion.yaw)
            isYawStale = false
        }
        isFishing = true
    }

    func endFishing() {
        isFishing = false
        isCastingArmed = false
    }

    /// Arms one cast attempt: until this is pressed, `RodMotionInterpreter` ignores a
    /// cast-classified pose entirely (see its own doc comment), so idly holding or moving the
    /// phone can never accidentally start charging a cast. Requires an actual fishing session and
    /// either an idle hook or a still-showing result screen (ADR-061) — the latter lets "Start
    /// Casting" double as World's old "Continue Fishing" tap, since `WorldViewModel.handle(_:)`
    /// dismisses `.result` back to `.idle` the instant it sees `RodState.isCastingArmed` true.
    /// `HookPhase.allowsCasting` itself is untouched (still only `.idle`), so a physical flick
    /// still can't actually fire a cast until World's dismissal round-trip completes — this only
    /// relaxes when the button may be *armed*, not when a cast may complete.
    func startCasting() {
        guard isFishing, hookPhase == .idle || hookPhase == .result, !isCastingArmed else { return }
        isCastingArmed = true
    }

    /// ADR-117: Rod's "Next" tutorial button — a momentary edge World reacts to, not a held state.
    /// Guarded by `isTutorialActive` so a stray press after the tutorial has already dismissed
    /// (e.g. a queued tap landing just after World's own dismissal) is a no-op.
    func advanceTutorial() {
        guard isTutorialActive else { return }
        tutorialAdvanceRequested = true
        publishState()
        tutorialAdvanceRequested = false
    }

    /// ADR-117: Rod's "Skip Tutorial" button — same momentary-edge shape as `advanceTutorial()`.
    func skipTutorial() {
        guard isTutorialActive else { return }
        tutorialSkipRequested = true
        publishState()
        tutorialSkipRequested = false
    }

    /// Requires `hookPhase == .idle` (ADR-064) rather than the old `!isFishing`-only gate — a
    /// player can recalibrate at any point the hook itself isn't mid-cast/fight, including
    /// mid-session. Motion during calibration can't be misread as a real cast/reel gesture:
    /// `profile.isComplete = false` makes `RodMotionInterpreter` report `.invalid` until it ends.
    func startCalibration() {
        guard hasMotionSample, hookPhase == .idle, !calibrationStep.isInProgress else { return }
        profileBeforeCalibration = motionInterpreter.profile.isComplete ? motionInterpreter.profile : nil
        motionInterpreter.profile.isComplete = false
        isCastingArmed = false
        calibrator.start()
        calibrationStep = calibrator.step
    }

    /// Goes back to the previous calibration, if there was one.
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
            // `.result` is deliberately excluded here (ADR-061): World auto-dismisses `.result`
            // back to `.idle` the instant it sees an armed cast, so a stale arm surviving the
            // brief `.result` window is exactly the point, not a bug — clearing it here would
            // race the very message that's supposed to carry it through.
            if phase != .idle, phase != .result {
                isCastingArmed = false
            }
            if phase != .hookInWater {
                fishingHaptics.stopInterest()
                fishingHaptics.stopBiteAlert()
            }
            if phase != .fishOnHook, phase != .reeling {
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
            // A real cast just fired — one "Start Casting" press only ever arms a single attempt.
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

    /// Reports a forward flick to World for an active bite window (ADR-088's "flick to set the
    /// hook") — reuses the exact same calibrated threshold as a cast release
    /// (`profile.castAcceleration`/`profile.castAccelerationSign`), per the request that every
    /// flick gesture be "flick device aja ke depan (atau sesuai arah cast)," not a new gesture to
    /// learn each time. Independent of `RodMotionInterpreter`/`isCastingArmed` entirely — casting
    /// can never be armed during `.hookInWater` anyway (`HookPhase.allowsCasting` is only `.idle`),
    /// so the two detectors can't double-fire for the same physical flick.
    ///
    /// **Disabled entirely during a fight (ADR-094), not just `.reeling` (ADR-090).** ADR-089's
    /// "flick to ease tension while `.fishOnHook`" mechanic kept misfiring even after two rounds of
    /// fixes (ADR-091's flick cooldown, ADR-093's post-hook grace window) — reported directly as
    /// still registering when it shouldn't ("flick movement ketika reel (hook: fish in hook) masih
    /// ke register, harusnya disable aja"). Rather than attempt a fourth patch, `.fishOnHook` is
    /// dropped from the guard entirely: no flick is ever detected/sent while a fish is hooked, only
    /// during the pre-hook bite window. `FishFightController.handleFightFlick()` is left in place,
    /// unreachable from Rod now rather than deleted, so re-enabling this is a one-line change if a
    /// more reliable trigger condition is found later — matching this project's own precedent for
    /// disabling a not-yet-working mechanic without discarding it (the QTE prompt system, ADR-078,
    /// was disabled the same way before being replaced outright in ADR-089).
    ///
    /// Edge-detected (`wasFlicking`) so a single flick reports once, not once per frame the
    /// acceleration stays past threshold — `flickCooldown` (ADR-091) still applies for whatever
    /// residual double-fire risk exists within the bite window itself.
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
