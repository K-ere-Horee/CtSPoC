//
//  WorldViewModel.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 15/07/26.
//

import RealityKit
import _RealityKit_SwiftUI
import Shared
import SwiftUI
import Combine
import simd

@MainActor
final class WorldViewModel: ObservableObject {

    enum Screen {
        case loading
        case onboarding
        case mainMenu
        case playing
    }

    @Published private(set) var screen: Screen = .loading
    @Published private(set) var rodState = RodState()
    @Published private(set) var connectionState: ConnectionState = .idle
    @Published private(set) var rodChoices: [NearbyRod] = []
    @Published private(set) var hookPhase: HookPhase = .idle
    @Published private(set) var isShowingCatchCutscene = false
    @Published private(set) var isShowingTutorial = false
    @Published private(set) var tutorialStepIndex = 0
    @Published private(set) var practice: ReelPractice?
    @Published private(set) var isShowingFishLog = false
    @Published private(set) var lastError: String?
    @Published private(set) var fps: Double = 0
    @Published private(set) var debugPlayerFacingCoordinate: SIMD3<Float>?
    @Published private(set) var debugCastLandingCoordinate: SIMD3<Float>?
    @Published private(set) var debugRawAimDegrees: Float?
    @Published private(set) var debugCorrectedAimDegrees: Float?

    private let transport: TransportHost

    private let waterHeight: Float = 0
    private let gravity: Float = 4.0

    /// Metres. Change these two to tune cast distance.
    private let minCastDistance: Float = 3.0
    private let maxCastDistance: Float = 18.0

    /// Must match `CastResolver`'s launch angles.
    private let minPowerLaunchAngle: Float = 0.15
    private let maxPowerLaunchAngle: Float = 0.65

    private var minPowerSpeed: Float {
        sqrt(minCastDistance * gravity / sin(2 * minPowerLaunchAngle))
    }
    private var maxPowerSpeed: Float {
        sqrt(maxCastDistance * gravity / sin(2 * maxPowerLaunchAngle))
    }

    private func castLaunchSpeed(forPower power: Float) -> Float {
        minPowerSpeed + power * (maxPowerSpeed - minPowerSpeed)
    }

    private func castLaunchAngle(forPower power: Float) -> Float {
        minPowerLaunchAngle + power * (maxPowerLaunchAngle - minPowerLaunchAngle)
    }

    private func castDistance(forPower power: Float) -> Float {
        let speed = castLaunchSpeed(forPower: power)
        return speed * speed * sin(2 * castLaunchAngle(forPower: power)) / gravity
    }

    /// Inverse of `castDistance(forPower:)`.
    private func castPower(forDistance target: Float) -> Float {
        var low: Float = 0
        var high: Float = 1
        for _ in 0..<24 {
            let mid = (low + high) / 2
            if castDistance(forPower: mid) < target {
                low = mid
            } else {
                high = mid
            }
        }
        return (low + high) / 2
    }

    lazy var castZoneBoundaryPowers: (green: Float, yellow: Float) = {
        let range = maxCastDistance - minCastDistance
        let greenEnd = minCastDistance + range / 3
        let yellowEnd = minCastDistance + range * 2 / 3
        return (castPower(forDistance: greenEnd), castPower(forDistance: yellowEnd))
    }()
    private let reelSpeed: Float = 3.375

    /// Radians, either side of straight ahead.
    private let castConeHalfAngle: Float = 135 * .pi / 180 / 2

    // MARK: - Debug: Forward Reference Ray (disabled, kept for later re-enabling)
    // private let debugForwardRayLength: Float = 20

    private let playerCameraPosition: SIMD3<Float> = [0, 2.4, -1.5]

    private let cameraPitchDownDegrees: Float = 6

    private let dockAnchorPosition: SIMD3<Float> = [0.22, 1.95, -2.1]

    /// Metres.
    private let hookLiftDistance: Float = 1.0

    private let hookLiftTargetPosition: SIMD3<Float> = [0.22, 1.95, -4.7]

    private let idleBobAmplitude: Float = 0.02
    private let idleBobFrequency: Float = 0.5
    private let interestDipAmplitude: Float = 0.06
    private let interestDipFrequency: Float = 2.0
    private var bobberBobPhase: Float = 0

    private let catchCutsceneLineTension: Float = 0.8

    private var rodRig: RodRigController?
    private var controllerEntity: Entity?
    private var hookEntity: ModelEntity?
    private var fishingRope: FishingLineRope?
    private let hookedFish = HookedFishScene(water: WaterEffects())
    private let wildlife = Wildlife()
    private var bobberDraught: Float = 0
    private var bobberTop: Float = 0
    private var playerCamera: Entity?
    private var hookVelocity = SIMD3<Float>.zero
    private var castLaunchPosition = SIMD3<Float>.zero
    private var pendingCastSolution: CastSolution?
    private enum TutorialStepKind: Int {
        case intro, startCast, cast, waitForBite, reelFight, end
    }
    private var currentTutorialStep: TutorialStepKind? { TutorialStepKind(rawValue: tutorialStepIndex) }
    private var lastSentTensionBand: FishFightController.TensionBand?
    private var hasStarted = false

    private var frameUpdateSubscription: EventSubscription?
    private var fpsFrameCount = 0
    private var fpsElapsedTime: TimeInterval = 0

    let fishFight = FishFightController()
    let sounds = FishingSounds(sounds: SoundManager())

    init(
        transport: TransportHost
    ) {
        self.transport = transport
        loadingStartedAt = Date()

        transport.onStateChange = { [weak self] state in
            Task { @MainActor in
                self?.connectionState = state
                guard let self else { return }
                if state == .disconnected || state == .failed {
                    self.isShowingFishLog = false
                    self.returnToMenu()
                    return
                }
                guard state == .ready else { return }
                // Rod may have missed changes while disconnected.
                self.lastError = nil
                Task { await self.send(.hookPhase(self.hookPhase)) }
                Task { await self.send(.caughtSpecies(self.fishFight.caughtSpeciesIDs)) }
            }
        }
        transport.onRodChoicesChange = { [weak self] rods in
            Task { @MainActor in
                guard let self, self.rodChoices != rods else { return }
                self.rodChoices = rods
            }
        }
        transport.onMessage = { [weak self] message in
            Task { @MainActor in self?.handle(message) }
        }
    }

    func start() {
        guard !hasStarted else { return }
        hasStarted = true
        presenterKeys = SecretKeys("97") { [weak self] in
            self?.fishFight.isMachineNext = true
            self?.sounds.machineArmed()
        }
        #if DEBUG
        // Debug: puts that fish on the next bite. 9 and 7 belong to `presenterKeys`.
        speciesKeys = [
            ("1", "skipjack_tuna"), ("2", "mekong_giant_catfish"), ("3", "grouper"), ("4", "giant_trevally"),
            ("5", "yellowfin_tuna"), ("6", "bluefin_tuna"), ("8", "marlin"), ("0", "sailfish")
        ].map { key, id in
            SecretKeys(key) { [weak self] in self?.fishFight.nextSpeciesID = id }
        }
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
        transport.disconnect()
        hasStarted = false
        presenterKeys?.stop()
        #if DEBUG
        speciesKeys.forEach { $0.stop() }
        #endif
        sounds.stopAll()
    }

    func retryConnection() {
        transport.disconnect()
        Task {
            do {
                try await transport.connect()
            } catch {
                lastError = error.localizedDescription
                connectionState = .failed
            }
        }
    }

    var pairedDeviceName: String? { transport.pairedDeviceName }
    var hasPairedDevice: Bool { transport.hasPairedDevice }

    func forgetPairedDevice() {
        transport.forgetPairedDevice()
    }

    func connect(to rod: NearbyRod) {
        transport.connect(toRod: rod.id)
    }

    func resetProgression() {
        fishFight.resetProgression()
        Self.hasSeenTutorial = false
        Self.hasPractised = false
    }

    // MARK: - Reeling practice

    private static let hasPractisedKey = "world.hasPractisedReeling"

    private static var hasPractised: Bool {
        get { UserDefaults.standard.bool(forKey: hasPractisedKey) }
        set { UserDefaults.standard.set(newValue, forKey: hasPractisedKey) }
    }

    private func beginPractice() {
        guard screen == .playing, hookPhase == .idle, practice == nil else { return }
        pendingCastSolution = nil
        practice = ReelPractice()
        setHookPhase(.practice)
    }

    private func finishPractice() {
        guard practice != nil else { return }
        practice = nil
        Self.hasPractised = true
        fishFight.resetForNewCast()
        hookedFish.hide()
        hookEntity?.isEnabled = false
        setHookPhase(.idle)
        beginTutorialIfNeeded()
    }

    private func updatePractice(deltaTime: Float) {
        guard var next = practice else { return }
        guard next.isPaused else {
            updateFight(deltaTime: deltaTime)
            return
        }
        let isRoundStarting = next.advancePause(deltaTime: deltaTime)
        practice = next
        if isRoundStarting { beginPracticeRound() }
    }

    private func beginPracticeRound() {
        guard let hookEntity else { return }
        hookEntity.position = [hookLiftTargetPosition.x, waterHeight, hookLiftTargetPosition.z - ReelPractice.startDistance]
        hookEntity.orientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        hookEntity.isEnabled = true
        fishLane = nil
        fishFight.beginPracticeFight()
        emit(.fishBite)
    }

    private func endPracticeRound(_ outcome: ReelPractice.Outcome) {
        practice?.endRound(outcome)
        fishFight.resetForNewCast()
        hookedFish.hide()
        hookEntity?.isEnabled = false
        switch outcome {
        case .landed: emit(.catchFish)
        case .snapped: emit(.lineBreak)
        case .escaped: emit(.fishEscaped)
        }
    }

    // MARK: - Onboarding

    private static let hasSeenOnboardingKey = "world.hasSeenOnboarding"

    private static var hasSeenOnboarding: Bool {
        UserDefaults.standard.bool(forKey: hasSeenOnboardingKey)
    }

    func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: Self.hasSeenOnboardingKey)
        screen = .mainMenu
    }

    func showOnboarding() {
        guard screen == .mainMenu else { return }
        screen = .onboarding
    }

    // MARK: - Tutorial

    private static let hasSeenTutorialKey = "world.hasSeenTutorial"

    private static var hasSeenTutorial: Bool {
        get { UserDefaults.standard.bool(forKey: hasSeenTutorialKey) }
        set { UserDefaults.standard.set(newValue, forKey: hasSeenTutorialKey) }
    }

    private func advanceTutorial(to step: TutorialStepKind) {
        tutorialStepIndex = step.rawValue
        sendTutorialState()
    }

    private func beginTutorialIfNeeded() {
        guard !Self.hasSeenTutorial else { return }
        isShowingTutorial = true
        tutorialStepIndex = 0
        sendTutorialState()
    }

    func dismissTutorial() {
        isShowingTutorial = false
        tutorialStepIndex = 0
        Self.hasSeenTutorial = true
        sendTutorialState()
    }

    private func sendTutorialState() {
        let isActive = isShowingTutorial
        let stepIndex = tutorialStepIndex
        let stepCount = TutorialView.steps.count
        Task { await send(.tutorialState(isActive: isActive, stepIndex: stepIndex, stepCount: stepCount)) }
    }

    func attachFrameLoop(to content: some RealityViewContentProtocol) {
        guard frameUpdateSubscription == nil else { return }
        frameUpdateSubscription = content.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            Task { @MainActor in
                self?.advance(deltaTime: Float(event.deltaTime))
            }
        }
    }

    private func advance(deltaTime: Float) {
        updateFPS(deltaTime: TimeInterval(deltaTime))
        guard hasStarted else { return }
        tick(deltaTime: deltaTime)
    }

    private func updateFPS(deltaTime: TimeInterval) {
        fpsFrameCount += 1
        fpsElapsedTime += deltaTime
        guard fpsElapsedTime >= 0.5 else { return }
        fps = Double(fpsFrameCount) / fpsElapsedTime
        fpsFrameCount = 0
        fpsElapsedTime = 0
    }

    private let loadingStartedAt: Date

    private static let minimumLoadingScreenDuration: TimeInterval = 10

    func sceneDidFinishLoading() async {
        guard screen == .loading else { return }
        let elapsed = Date().timeIntervalSince(loadingStartedAt)
        let remaining = Self.minimumLoadingScreenDuration - elapsed
        if remaining > 0 {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
        }
        guard screen == .loading else { return }
        screen = Self.hasSeenOnboarding ? .mainMenu : .onboarding
    }

    func makeSceneEntity() async -> Entity {
        let root = Entity()

        let environment = await EnvironmentSceneBuilder.build(
            ripples: hookedFish.water.ripples?.texture, underwater: hookedFish.underwater
        )
        root.addChild(environment)
        await EnvironmentSceneBuilder.applySkyLight(to: root)

        let camera = makePlayerCamera()
        playerCamera = camera
        root.addChild(camera)

        let rig = await RodRigController.load()
        root.addChild(rig.root)
        controllerEntity = rig.root
        rodRig = rig

        let hook = ModelEntity()
        hook.name = "Hook"
        if let bobber = try? await Entity(named: "prop_bobber_01") {
            bobber.position.y = -bobberFloatHeight
            hook.addChild(bobber)
            let bounds = bobber.visualBounds(relativeTo: hook)
            bobberDraught = -bounds.min.y
            bobberTop = bounds.max.y
        }
        hook.isEnabled = false
        hookEntity = hook
        root.addChild(hook)

        let rope = FishingLineRope()
        fishingRope = rope
        root.addChild(rope.root)
        rig.setSkeletalLineVisible(false)

        root.addChild(hookedFish.water.root)
        await hookedFish.load(into: root)
        await wildlife.load(into: root)
        wildlife.onCall = { [sounds] call, pan, nearness in
            sounds.wildlifeCalled(call, pan: pan, nearness: nearness)
        }

        // root.addChild(makeDebugForwardRay())

        return root
    }

    // MARK: - Debug: Forward Reference Ray (disabled, kept for later re-enabling)
    // private func makeDebugForwardRay() -> Entity {
    //     let ray = ModelEntity(
    //         mesh: .generateBox(size: [0.03, 0.03, debugForwardRayLength]),
    //         materials: [UnlitMaterial(color: .red)]
    //     )
    //     ray.name = "DebugForwardRay"
    //     ray.position = dockAnchorPosition + SIMD3<Float>(0, 0, -debugForwardRayLength / 2)
    //     return ray
    // }

    /// Non-AR `RealityView` has no camera of its own.
    private func makePlayerCamera() -> Entity {
        let camera = PerspectiveCamera()
        camera.name = "PlayerCamera"
        camera.components.set(
            PerspectiveCameraComponent(fieldOfViewInDegrees: 46.4, fieldOfViewOrientation: .vertical)
        )

        resetCameraToPlayerPose(camera)
        return camera
    }

    private func resetCameraToPlayerPose(_ camera: Entity) {
        let pitch = cameraPitchDownDegrees * .pi / 180
        let forward = SIMD3<Float>(0, -sin(pitch), -cos(pitch))
        camera.look(
            at: playerCameraPosition + forward,
            from: playerCameraPosition,
            relativeTo: nil
        )
    }

    private func updateCameraFollow(deltaTime: Float) {
        guard let playerCamera, let hookEntity else { return }

        if let view = hookedFish.camera {
            playerCamera.look(at: view.target, from: view.eye, relativeTo: nil)
            return
        }

        let followsHook = hookPhase == .flying || (hookPhase.isFight && hookEntity.isEnabled)
        guard followsHook else {
            followedHookX = hookEntity.position.x
            resetCameraToPlayerPose(playerCamera)
            return
        }

        let nearDock = min(1, max(0, (hookEntity.position.z + 9) / 3))
        let distance = hookedFish.viewingDistance
        let closeness = distance / 2.7
        let blend = fishFight.rhythm == nil ? 1 : 1 - exp(-4 * deltaTime)
        followedHookX += (hookEntity.position.x - followedHookX) * blend
        let followed = SIMD3<Float>(followedHookX, hookEntity.position.y, hookEntity.position.z)
        playerCamera.look(
            at: followed + [0, 0.45 * closeness, 0],
            from: followed + [0, 1.25 * closeness + 0.55 * nearDock, distance],
            relativeTo: nil
        )
        shakeCamera(playerCamera, distance: distance, deltaTime: deltaTime)
    }

    private func shakeCamera(_ camera: Entity, distance: Float, deltaTime: Float) {
        guard shake > 0.01, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        shakeTime += deltaTime
        let offset = SIMD2<Float>(
            sin(shakeTime * 71) + 0.6 * sin(shakeTime * 113),
            sin(shakeTime * 83) + 0.6 * sin(shakeTime * 131)
        ) * shake * 0.022 * distance
        camera.position += camera.orientation.act([offset.x, offset.y, 0])
        shake *= exp(-4.5 * deltaTime)
    }

    func continueFishing() {
        guard hookPhase == .result, !isShowingCatchCutscene else { return }
        hookedFish.hide()
        hookEntity?.isEnabled = false
        setHookPhase(.idle)
    }

    private func returnToMenu() {
        // The scene is still loading underneath.
        guard screen != .mainMenu, screen != .loading else { return }
        hookVelocity = .zero
        hookEntity?.isEnabled = false
        hookedFish.hide()
        isShowingCatchCutscene = false
        sounds.catchCutsceneEnded()
        if isShowingTutorial, currentTutorialStep == .end {
            dismissTutorial()
        }
        isShowingTutorial = false
        practice = nil
        fishFight.resetForNewCast()
        setHookPhase(.idle)
        screen = .mainMenu
    }

    private func setHookPhase(_ phase: HookPhase) {
        guard hookPhase != phase else { return }
        hookPhase = phase
        sounds.handlePhaseChange(phase)
        Task { await send(.hookPhase(phase)) }

        if isShowingTutorial, phase == .fishOnHook, currentTutorialStep == .waitForBite {
            advanceTutorial(to: .reelFight)
        }
    }

    private func tick(deltaTime: Float) {
        updateRodPose(deltaTime: deltaTime)
        updateCameraFollow(deltaTime: deltaTime)
        // The rod tip would cut across the fish.
        rodRig?.root.isEnabled = !hookedFish.isLifting
        rodRig?.applyLineTension(isShowingCatchCutscene ? catchCutsceneLineTension : lineTension(for: hookPhase))
        rodRig?.applyReelSpin(reelSpeed: rodState.reelSpeed, isReeling: rodState.action == .reeling, deltaTime: deltaTime)

        switch hookPhase {
        case .idle:
            if rodState.action == .casting {
                if let solution = pendingCastSolution {
                    launchHook(solution: solution)
                    pendingCastSolution = nil
                }
            }
        case .flying:
            simulateFlyingHook(deltaTime: deltaTime)
        case .hookInWater:
            switch fishFight.updateSearching(deltaTime: deltaTime) {
            case .interested:
                emit(.fishInterested)
            case .biteAlert:
                emit(.biteAlert)
            case .gaveUp:
                emit(.fishGaveUp)
            case nil:
                break
            }
            if rodState.action == .reeling {
                reelHook(deltaTime: deltaTime)
            } else {
                updateBobberFloat(deltaTime: deltaTime)
            }
        case .result:
            if hookedFish.isLifting {
                updateCatchCutscene(deltaTime: deltaTime)
            }
        case .fishOnHook, .reeling:
            updateFight(deltaTime: deltaTime)
        case .practice:
            updatePractice(deltaTime: deltaTime)
        }

        wildlife.update(
            deltaTime: deltaTime,
            hook: hookEntity?.isEnabled == true ? hookEntity?.position : nil,
            listener: playerCamera,
            water: hookedFish.water
        )
        updateHookedFish(deltaTime: deltaTime)
        updateFishingRope(deltaTime: deltaTime)

        sounds.updateReelLoop(active: rodState.action == .reeling && hookPhase != .idle && hookPhase != .flying && hookPhase != .result)
        sounds.updateAmbienceLoop(active: screen == .playing)
        sounds.updateIdleLoop(active: screen == .mainMenu || screen == .onboarding)
        sounds.updateReelFightLoop(active: screen == .playing && hookPhase.isFight && fishFight.hasFishOnHook)
        syncTensionBand()
    }

    private func updateFight(deltaTime: Float) {
        if rodState.action == .reeling {
            reelHook(deltaTime: deltaTime)
        } else {
            driftHookAway(deltaTime: deltaTime)
            if practice == nil { setHookPhase(.fishOnHook) }
        }
        swerveHook(deltaTime: deltaTime)

        let previousPhase = fishFight.rhythm?.phase
        defer {
            if fishFight.rhythm?.phase == .reel, previousPhase == .buffer {
                shake = 1
                emit(.reelMoment)
            }
        }
        if let failure = fishFight.updateFight(
            deltaTime: deltaTime,
            isReeling: rodState.action == .reeling,
            reelSpeed: rodState.reelSpeed,
            hookDistance: hookDistanceFromRod(),
            laneEdge: hookEntity.flatMap { fishLane?.edge(at: $0.position) } ?? 0
        ) {
            resolveFightFailure(failure)
        }
    }

    private func swerveHook(deltaTime: Float) {
        guard let hookEntity, let rhythm = fishFight.rhythm else {
            fishLane = nil
            return
        }
        let lane = fishLane ?? FishLane(rod: dockAnchorPosition, hook: hookEntity.position)
        fishLane = lane
        hookEntity.position = lane.move(hookEntity.position, sideways: rhythm.sidewaysVelocity * deltaTime)
    }

    private func hookDistanceFromRod() -> Float {
        guard let controllerEntity, let hookEntity else { return 0 }
        return simd_length(controllerEntity.position - hookEntity.position)
    }

    private func updateFishingRope(deltaTime: Float) {
        guard let fishingRope, let tip = rodRig?.tipEndPosition, let hookEntity else { return }
        let knot = hookEntity.convert(position: [0, bobberTop, 0], to: nil)

        if hookedFish.isLifting {
            fishingRope.setHidden(false)
            fishingRope.update(
                tip: hookedFish.lineTop,
                hook: knot,
                viewer: playerCamera?.position(relativeTo: nil) ?? playerCameraPosition,
                deltaTime: deltaTime
            )
            return
        }

        let inWater = hookEntity.isEnabled
            && (hookPhase == .hookInWater || hookPhase.isFight)

        guard inWater else {
            fishingRope.setHidden(true)
            return
        }

        let hook = hookEntity.position(relativeTo: nil)
        fishingRope.setHidden(false)
        fishingRope.update(
            tip: tip,
            hook: knot,
            viewer: playerCamera?.position(relativeTo: nil) ?? playerCameraPosition,
            deltaTime: deltaTime
        )
        leanHookTowardRod(tip: tip, hook: hook)

        #if DEBUG
        debugRopeLogTimer += deltaTime
        if debugRopeLogTimer >= 1.0 {
            debugRopeLogTimer = 0
            let rawTip = rodRig?.tipPosition ?? .zero
            print("[ADR-113] tipEndPosition=\(tip) tipPosition=\(rawTip) hook=\(hook) controllerPos=\(controllerEntity?.position(relativeTo: nil) ?? .zero) ropeFirst=\(fishingRope.debugFirstPoint) ropeLast=\(fishingRope.debugLastPoint)")
        }
        #endif
    }

    #if DEBUG
    private var debugRopeLogTimer: Float = 0
    #endif

    private func leanHookTowardRod(tip: SIMD3<Float>, hook: SIMD3<Float>) {
        guard let hookEntity else { return }
        let toTip = tip - hook
        let horizontal = SIMD3<Float>(toTip.x, 0, toTip.z)
        guard simd_length(horizontal) > 1e-4 else { return }

        let leanDirection = simd_normalize(horizontal)
        let targetUp = simd_normalize(SIMD3<Float>(0, 1, 0) + leanDirection * 0.36)
        hookEntity.orientation = simd_quatf(from: [0, 1, 0], to: targetUp)
    }

    private func syncTensionBand() {
        let band = fishFight.tensionBand
        guard band != lastSentTensionBand else { return }
        lastSentTensionBand = band

        guard let band else { return }
        let event: FishingEvent = switch band {
        case .low: .reelTensionLow
        case .medium: .reelTensionMedium
        case .high: .reelTensionHigh
        }
        emit(event)
    }

    private func resolveFightFailure(_ failure: FishFightController.FightFailure) {
        guard practice == nil else {
            endPracticeRound(failure == .lineBreak ? .snapped : .escaped)
            return
        }
        switch failure {
        case .escaped:
            hookEntity?.isEnabled = false
            setHookPhase(.idle)
            emit(.fishEscaped)
        case .lineBreak:
            hookEntity?.isEnabled = false
            setHookPhase(.idle)
            emit(.lineBreak)
        }
        if isShowingTutorial, currentTutorialStep == .reelFight {
            advanceTutorial(to: .startCast)
        }
    }

    private func updateBobberFloat(deltaTime: Float) {
        guard let hookEntity else { return }
        bobberBobPhase += deltaTime

        let idleBob = sin(bobberBobPhase * idleBobFrequency * 2 * .pi) * idleBobAmplitude
        let interestDip = fishFight.isFishInterested
            ? -abs(sin(bobberBobPhase * interestDipFrequency * 2 * .pi)) * interestDipAmplitude
            : 0

        hookEntity.position.y = waterHeight + bobberFloatHeight + idleBob + interestDip
    }

    private let bobberFloatHeight: Float = 0.04

    private func ensureFightDistance() {
        guard let controllerEntity, let hookEntity else { return }

        let directionToRod = controllerEntity.position - hookEntity.position
        let distance = simd_length(directionToRod)
        guard distance < fishFight.minimumFightDistance else { return }

        let awayDirection = distance > 0.0001 ? -simd_normalize(directionToRod) : SIMD3<Float>(0, 0, -1)
        hookEntity.position += awayDirection * (fishFight.minimumFightDistance - distance)
    }

    private func driftHookAway(deltaTime: Float) {
        guard let hookEntity else { return }

        let step = fishFight.fishPullSpeed * deltaTime
        let horizontalOffset = SIMD3<Float>(
            hookLiftTargetPosition.x - hookEntity.position.x,
            0,
            hookLiftTargetPosition.z - hookEntity.position.z
        )
        let horizontalDistance = simd_length(horizontalOffset)

        if horizontalDistance <= hookLiftDistance {
            let directionToTarget = hookLiftTargetPosition - hookEntity.position
            guard simd_length(directionToTarget) > 0.0001 else { return }
            hookEntity.position -= simd_normalize(directionToTarget) * step
        } else {
            guard horizontalDistance > 0.0001 else { return }
            hookEntity.position -= simd_normalize(horizontalOffset) * step
            hookEntity.position.y = waterHeight
        }
    }

    /// The rod root never moves; only its rotation follows the phone.
    private func updateRodPose(deltaTime: Float) {
        guard let controllerEntity else { return }

        // Rod sends fewer states than World draws frames.
        let blend = 1 - exp(-rodFollowRate * deltaTime)
        displayedRodHeading += (Float(rodState.orientation.heading) - displayedRodHeading) * blend
        displayedRodTilt += (Float(rodState.orientation.tilt) - displayedRodTilt) * blend

        controllerEntity.position = dockAnchorPosition
        controllerEntity.orientation = rodRotation(heading: displayedRodHeading, tilt: displayedRodTilt)

        rodRig?.applyBend(pitch: Double(displayedRodTilt), roll: 0)
    }

    private func rodRotation(heading: Float, tilt: Float) -> simd_quatf {
        let elevation = min(rodElevationRange.upperBound, max(rodElevationRange.lowerBound, rodRestPitch + tilt))
        return simd_quatf(angle: heading, axis: [0, 1, 0]) * simd_quatf(angle: elevation, axis: [1, 0, 0])
    }

    private let rodRestPitch: Float = .pi / 6
    private let rodElevationRange: ClosedRange<Float> = (-15 * .pi / 180)...(110 * .pi / 180)
    private let rodFollowRate: Float = 30
    private var displayedRodHeading: Float = 0
    private var displayedRodTilt: Float = 0

    private func lineTension(for phase: HookPhase) -> Float {
        switch phase {
        case .idle: return 0
        case .flying: return 0.9
        case .hookInWater: return 0.3
        case .fishOnHook, .reeling, .practice: return 0.8
        case .result: return 0
        }
    }

    private func launchHook(solution: CastSolution) {
        guard
            let controllerEntity,
            let hookEntity,
            rodRig?.tipPosition != nil
        else {
            #if DEBUG
            print("[CAST] launchHook rejected: scene not ready (controllerEntity=\(self.controllerEntity != nil) hookEntity=\(self.hookEntity != nil) tip=\(self.rodRig?.tipPosition != nil))")
            #endif
            return
        }

        // Not from the flicked tip: cast distances assume the resting height.
        let heading = Float(rodState.orientation.heading)
        let swungOrientation = controllerEntity.orientation
        controllerEntity.orientation = rodRotation(heading: heading, tilt: 0)
        let restingTip = rodRig?.tipPosition
        controllerEntity.orientation = swungOrientation
        guard let tipPosition = restingTip else { return }

        hookEntity.isEnabled = true
        hookEntity.position = tipPosition
        hookEntity.scale = SIMD3<Float>(repeating: 1)
        hookEntity.orientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        castLaunchPosition = tipPosition
        let angle = solution.launchAngle

        let clampedYawAngle = max(-castConeHalfAngle, min(castConeHalfAngle, heading))
        let horizontal = SIMD3<Float>(-sin(clampedYawAngle), 0, -cos(clampedYawAngle))

        debugRawAimDegrees = heading * 180 / .pi
        debugCorrectedAimDegrees = clampedYawAngle * 180 / .pi

        let speed = castLaunchSpeed(forPower: solution.power)
        hookVelocity = horizontal * (cos(angle) * speed)
            + SIMD3<Float>(0, sin(angle) * speed, 0)

        sounds.castLaunched()
        setHookPhase(.flying)
    }

    private func simulateFlyingHook(deltaTime: Float) {
        guard let hookEntity else { return }

        hookVelocity.y -= gravity * deltaTime
        hookEntity.position += hookVelocity * deltaTime

        guard hookEntity.position.y <= waterHeight else { return }
        hookEntity.position.y = waterHeight
        hookVelocity = .zero
        let landingPoint = SIMD3<Float>(hookEntity.position.x, 0, hookEntity.position.z)
        let launchPoint = SIMD3<Float>(castLaunchPosition.x, 0, castLaunchPosition.z)
        let castDistance = simd_distance(landingPoint, launchPoint)

        debugCastLandingCoordinate = landingPoint
        debugPlayerFacingCoordinate = launchPoint + SIMD3<Float>(0, 0, -1) * castDistance

        fishFight.resetForNewCast(castDistance: castDistance)
        bobberBobPhase = 0
        setHookPhase(.hookInWater)
        hookedFish.water.splash(at: hookEntity.position, strength: 0.3)
        emit(.hookSplash)
    }

    private func reelHook(deltaTime: Float) {
        guard let hookEntity else { return }

        let horizontalOffset = SIMD3<Float>(
            hookLiftTargetPosition.x - hookEntity.position.x,
            0,
            hookLiftTargetPosition.z - hookEntity.position.z
        )
        let horizontalDistance = simd_length(horizontalOffset)

        // Close enough: land now.
        if horizontalDistance <= hookLiftDistance, practice != nil {
            endPracticeRound(.landed)
            return
        } else if horizontalDistance <= hookLiftDistance {
            let caughtFish = fishFight.hasFishOnHook
            if caughtFish {
                fishFight.resolveCatch()
                beginCatchCutscene(from: hookEntity.position)
                emit(.catchFish)
                if fishFight.lastCatchResult?.speciesID == MachineCatch.species.id { sounds.machineCaught() }
                Task { await send(.caughtSpecies(fishFight.caughtSpeciesIDs)) }
                if isShowingTutorial, currentTutorialStep == .reelFight {
                    advanceTutorial(to: .end)
                }
            } else {
                hookEntity.isEnabled = false
            }
            setHookPhase(caughtFish ? .result : .idle)
            return
        } else {
            let pullSpeedPerUnit = fishFight.hasFishOnHook ? fishFight.reelPullSpeed : reelSpeed
            let playerSpeed = max(fishFight.rhythm == nil ? 0.39375 : 0, rodState.reelSpeed * pullSpeedPerUnit)
            let netSpeed = playerSpeed - fishFight.fishPullSpeed
            let step = netSpeed * deltaTime

            let horizontalDirection = simd_normalize(horizontalOffset)
            if step >= 0 {
                hookEntity.position += horizontalDirection * min(horizontalDistance, step)
            } else {
                hookEntity.position -= horizontalDirection * (-step)
            }
            hookEntity.position.y = waterHeight
        }

        // Reeling an empty line stays `.hookInWater`.
        if fishFight.hasFishOnHook, practice == nil {
            setHookPhase(.reeling)
        }
    }

    private func beginCatchCutscene(from position: SIMD3<Float>) {
        guard let result = fishFight.lastCatchResult else { return }
        hookedFish.beginLift(speciesID: result.speciesID, lengthInCentimetres: result.length, from: position)
        wildlife.startle()
        isShowingCatchCutscene = true
        sounds.catchCutsceneBegan()
    }

    private func updateCatchCutscene(deltaTime: Float) {
        let isPlaying = hookedFish.advanceLift(deltaTime: deltaTime)
        hookEntity?.orientation = simd_quatf(from: [0, 1, 0], to: hookedFish.lineDirection)
        hookEntity?.position = hookedFish.mouth + hookedFish.lineDirection * bobberDraught * hookedFish.hookScale
        guard !isPlaying, isShowingCatchCutscene else { return }
        isShowingCatchCutscene = false
        sounds.catchCutsceneEnded()
    }

    private func updateHookedFish(deltaTime: Float) {
        defer {
            hookedFish.water.update(deltaTime: deltaTime)
            hookedFish.updateUnderwater(eye: playerCamera, deltaTime: deltaTime)
        }
        guard let hookEntity, hookEntity.isEnabled else { return }

        switch hookPhase {
        case .fishOnHook, .reeling, .practice:
            guard let catchInProgress = fishFight.catchInProgress else { return }
            hookedFish.tow(
                speciesID: catchInProgress.speciesID,
                lengthInCentimetres: catchInProgress.length,
                behind: hookEntity.position,
                towards: dockAnchorPosition,
                struggle: fishFight.rhythm.map { $0.phase == .buffer ? 1 : 0.4 } ?? fishFight.lineTension,
                turn: fishFight.rhythm?.turn ?? 0,
                deltaTime: deltaTime
            )
        case .hookInWater:
            hookedFish.hide()
            let bob = (hookEntity.position.y - lastBobberHeight) * 0.6
            hookedFish.water.stir(at: hookEntity.position, radius: 0.09, by: min(0.03, max(-0.03, bob)))
        case .idle, .flying:
            hookedFish.hide()
        case .result:
            break
        }
        hookEntity.scale = SIMD3(repeating: hookedFish.hookScale)
        lastBobberHeight = hookEntity.position.y
    }

    private var lastBobberHeight: Float = 0
    private var followedHookX: Float = 0
    /// 1 when a reel moment begins, falling to 0.
    private var shake: Float = 0
    private var shakeTime: Float = 0
    private var fishLane: FishLane?
    private var presenterKeys: SecretKeys?
    #if DEBUG
    private var speciesKeys: [SecretKeys] = []
    #endif

    private func handle(_ message: NetworkMessage) {
        switch message {
        case let .state(state):
            handleState(state)
        case .fishingEvent(.fightFlick):
            fishFight.handleFightFlick()
        case .fishingEvent(.practiceRequested):
            if !isShowingTutorial { beginPractice() }
        case .fishingEvent(.practiceFinished):
            finishPractice()
        case .fishingEvent(.fishLogOpened):
            isShowingFishLog = true
        case .fishingEvent(.fishLogClosed):
            isShowingFishLog = false
        case .fishingEvent(.hookSet):
            if fishFight.handleHookSetFlick() {
                setHookPhase(.fishOnHook)
                ensureFightDistance()
                fishLane = nil
                emit(.fishBite)
            }
        default:
            break
        }
    }

    private func handleState(_ state: RodState) {
        let wasFishing = rodState.isFishing
        let wasTutorialAdvanceRequested = rodState.tutorialAdvanceRequested
        let wasTutorialSkipRequested = rodState.tutorialSkipRequested
        let wasCastingArmed = rodState.isCastingArmed
        rodState = state
        if let solution = state.castSolution, state.action == .casting {
            pendingCastSolution = solution
        }
        if state.isCastingArmed {
            continueFishing()
        }
        connectionState = .streaming

        if state.isFishing, !wasFishing {
            screen = .playing
            if Self.hasPractised { beginTutorialIfNeeded() } else { beginPractice() }
        } else if !state.isFishing, wasFishing {
            returnToMenu()
        }

        if isShowingTutorial, currentTutorialStep == .intro {
            if state.tutorialAdvanceRequested, !wasTutorialAdvanceRequested {
                advanceTutorial(to: .startCast)
            }
            if state.tutorialSkipRequested, !wasTutorialSkipRequested {
                advanceTutorial(to: .startCast)
            }
        }

        if isShowingTutorial, currentTutorialStep == .startCast, state.isCastingArmed, !wasCastingArmed {
            advanceTutorial(to: .cast)
        }

        if isShowingTutorial, currentTutorialStep == .cast, pendingCastSolution != nil {
            advanceTutorial(to: .waitForBite)
        }

        if isShowingTutorial, currentTutorialStep == .end, state.isCastingArmed, !wasCastingArmed {
            dismissTutorial()
        }
    }

    private func emit(_ event: FishingEvent) {
        sounds.handle(event)
        Task { await send(.fishingEvent(event)) }
    }

    private func send(_ message: NetworkMessage) async {
        do {
            try await transport.send(message)
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }
}
