//
//  FishFightController.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 18/07/26.
//

import Shared
import Combine

@MainActor
final class FishFightController: ObservableObject {

    enum FightFailure {
        case escaped
        case lineBreak
    }

    enum TensionBand {
        case low
        case medium
        case high
    }

    enum SearchEvent {
        case interested
        case biteAlert
        case gaveUp
    }

    @Published private(set) var hasFishOnHook = false
    @Published private(set) var isFishInterested = false
    @Published private(set) var isBiteWindowActive = false
    /// 1 -> 0 while the bite window is open.
    @Published private(set) var biteWindowProgress: Float = 0
    /// 0 = slack, fish escapes. 1 = snaps.
    @Published private(set) var lineTension: Float = 0
    /// `nil` for species without a `fightPattern`.
    @Published private(set) var rhythm: FishFightRhythm?
    @Published private(set) var caughtCount = 0
    @Published private(set) var lastCatchResult: FishCatchResult?
    @Published private(set) var lastCastDistance: Float = 0

    private let config: FishFightConfig
    private let maxExpectedCastDistance: Float = 20.0
    let minimumFightDistance: Float = 0.4

    private var interestTimer = Float.random(in: 0.8...2.0)
    private var biteTimer: Float = 0
    private var biteWindowTimer: Float = 0
    private var biteAttemptsUsed = 0
    private var fightFlickGraceTimer: Float = 0
    private var currentSpecies: FishSpecies?
    private var currentWeight: Double = 0
    private var currentLength: Double = 0
    var catchInProgress: (speciesID: String, length: Double)? {
        currentSpecies.map { ($0.id, currentLength) }
    }
    private var isPractice = false
    var isMachineNext = false
    #if DEBUG
    var nextSpeciesID: String?
    #endif
    private var currentCastDistance: Float = 0
    private var fightStartDistance: Float?
    private let recordStore: FishRecordStore
    private let progressionStore: ProgressionStore

    var caughtSpeciesIDs: Set<String> {
        recordStore.caughtSpeciesIDs
    }

    init(
        recordStore: FishRecordStore = FishRecordStore(),
        progressionStore: ProgressionStore = ProgressionStore(),
        config: FishFightConfig = FishFightConfig()
    ) {
        self.recordStore = recordStore
        self.progressionStore = progressionStore
        self.config = config
    }

    func catchCount(forSpeciesID speciesID: String) -> Int {
        recordStore.catchCount(for: speciesID)
    }

    func bestWeight(forSpeciesID speciesID: String) -> Double? {
        recordStore.bestWeight(for: speciesID)
    }

    var level: Int { progressionStore.level }

    func isUnlocked(_ tier: FishTier) -> Bool {
        progressionStore.unlockedTiers.contains(tier)
    }

    func resetProgression() {
        progressionStore.reset()
        recordStore.resetCounts()
    }

    func resetForNewCast(castDistance: Float = 0) {
        hasFishOnHook = false
        isFishInterested = false
        isBiteWindowActive = false
        biteWindowProgress = 0
        biteWindowTimer = 0
        biteAttemptsUsed = 0
        fightFlickGraceTimer = 0
        currentSpecies = nil
        isPractice = false
        rhythm = nil
        lineTension = 0
        interestTimer = Float.random(in: 0.8...2.0)
        currentCastDistance = castDistance
        lastCastDistance = castDistance
        fightStartDistance = nil
    }

    func beginPracticeFight() {
        resetForNewCast()
        let species = ReelPractice.species
        isPractice = true
        currentSpecies = species
        currentWeight = species.weightRange.min
        currentLength = species.lengthRange.min
        rhythm = species.fightPattern.map { FishFightRhythm(pattern: $0, sizeRatio: 0.5, config: config) }
        hasFishOnHook = true
        lineTension = config.initialTension
    }

    @discardableResult
    func updateSearching(deltaTime: Float) -> SearchEvent? {
        guard !hasFishOnHook else { return nil }

        if isBiteWindowActive {
            biteWindowTimer -= deltaTime
            biteWindowProgress = max(0, biteWindowTimer / config.biteWindowDuration)
            guard biteWindowTimer <= 0 else { return nil }

            isBiteWindowActive = false
            biteWindowProgress = 0
            biteAttemptsUsed += 1
            if biteAttemptsUsed >= config.maxBiteAttempts {
                isFishInterested = false
                biteAttemptsUsed = 0
                interestTimer = Float.random(in: 0.8...2.0)
                return .gaveUp
            }
            biteTimer = Float.random(in: config.biteRetryMinInterval...config.biteRetryMaxInterval)
            return nil
        }

        guard isFishInterested else {
            interestTimer -= deltaTime
            guard interestTimer <= 0 else { return nil }
            isFishInterested = true
            biteTimer = Float.random(in: 0.8...2.0)
            return .interested
        }

        biteTimer -= deltaTime
        guard biteTimer <= 0 else { return nil }

        isBiteWindowActive = true
        biteWindowTimer = config.biteWindowDuration
        biteWindowProgress = 1
        return .biteAlert
    }

    @discardableResult
    func handleHookSetFlick() -> Bool {
        guard isBiteWindowActive else { return false }
        isBiteWindowActive = false
        biteWindowProgress = 0
        biteAttemptsUsed = 0

        let isMachine = isMachineNext || Int.random(in: 1...MachineCatch.odds) == 1
        isMachineNext = false
        var species = isMachine ? MachineCatch.species : FishCatalog.randomSpecies(unlockedTiers: progressionStore.unlockedTiers)
        #if DEBUG
        if let forced = FishCatalog.all.first(where: { $0.id == nextSpeciesID }) { species = forced }
        nextSpeciesID = nil
        #endif
        currentSpecies = species
        let window = sizeRollWindow
        currentWeight = Self.biasedRoll(in: species.weightRange, floorRatio: window.floor, ceilingRatio: window.ceiling)
        currentLength = Self.biasedRoll(in: species.lengthRange, floorRatio: window.floor, ceilingRatio: window.ceiling)
        rhythm = species.fightPattern.map { FishFightRhythm(pattern: $0, sizeRatio: sizeRatio, config: config) }
        hasFishOnHook = true
        isFishInterested = false
        lineTension = config.initialTension

        // The hook-set flick's follow-through must not count as a fight flick.
        fightFlickGraceTimer = config.fightFlickGraceDuration

        return true
    }

    @discardableResult
    func updateFight(deltaTime: Float, isReeling: Bool, reelSpeed: Float, hookDistance: Float, laneEdge: Float = 0) -> FightFailure? {
        guard hasFishOnHook else { return nil }

        if fightFlickGraceTimer > 0 {
            fightFlickGraceTimer = max(0, fightFlickGraceTimer - deltaTime)
        }

        if fightStartDistance == nil {
            fightStartDistance = hookDistance
        }
        if let start = fightStartDistance, hookDistance > start + effectiveEscapeDistanceAllowance {
            resolve(outcome: .escaped)
            return .escaped
        }

        if var rhythm {
            rhythm.advance(deltaTime: deltaTime, laneEdge: laneEdge)
            lineTension = rhythm.tension(after: lineTension, isReeling: isReeling, reelSpeed: reelSpeed, deltaTime: deltaTime)
            self.rhythm = rhythm
        } else {
            let reelPull = isReeling ? reelSpeed * config.baseReelTensionRate : 0
            lineTension = min(1, max(0, lineTension + (reelPull - effectiveFishPullRate) * deltaTime))
        }

        if lineTension <= 0 {
            resolve(outcome: .escaped)
            return .escaped
        }
        if lineTension >= 1 {
            resolve(outcome: .lineBreak)
            return .lineBreak
        }
        return nil
    }

    @discardableResult
    func handleFightFlick() -> Bool {
        guard hasFishOnHook, fightFlickGraceTimer <= 0 else { return false }
        lineTension = max(0, lineTension - config.fightFlickRelief)
        return true
    }

    var tensionBand: TensionBand? {
        guard hasFishOnHook else { return nil }
        if rhythm?.phase == .buffer { return .low }
        if lineTension >= config.tensionBandHighThreshold { return .high }
        if lineTension >= config.tensionBandMediumThreshold { return .medium }
        return .low
    }

    /// m/s.
    var fishPullSpeed: Float {
        guard hasFishOnHook else { return 0 }
        if let rhythm { return rhythm.pullSpeed }
        return config.basePullSpeed * (1 + resistance * config.pullSpeedResistanceMultiplier)
    }

    /// m/s at full reel speed.
    var reelPullSpeed: Float {
        let low = config.reelSpeedSafeTension
        let high = config.reelSpeedDangerTension
        let base: Float
        if rhythm != nil || lineTension <= low {
            base = config.reelPullSpeedSafe
        } else if lineTension >= high {
            base = config.reelPullSpeedDanger
        } else {
            let t = (lineTension - low) / max(0.0001, high - low)
            base = config.reelPullSpeedSafe + (config.reelPullSpeedDanger - config.reelPullSpeedSafe) * t
        }
        let dragFactor = max(config.minimumReelSpeedFactor, 1 - resistance * config.reelSpeedResistanceDrag)
        return base * dragFactor * (rhythm?.reelFactor ?? 1)
    }

    func resolveCatch() {
        guard hasFishOnHook else { return }
        if !isPractice { caughtCount += 1 }
        resolve(outcome: .caught)
    }

    private func resolve(outcome: FishCatchResult.Outcome) {
        guard let species = currentSpecies else { return }
        guard !isPractice else {
            resetForNewCast()
            return
        }

        var stars = 0
        var coins = 0
        var isNewRecord = false
        if outcome == .caught, species.id == MachineCatch.species.id {
            // Not a fish: no tier, no record.
            coins = species.value
        } else if outcome == .caught {
            stars = Self.stars(forWeight: currentWeight, in: species.weightRange)
            coins = Self.coins(baseValue: species.value, stars: stars)
            isNewRecord = recordStore.recordCatch(speciesID: species.id, weight: currentWeight)
            progressionStore.recordCatch(tier: species.tier)
        }

        lastCatchResult = FishCatchResult(
            speciesName: species.name,
            speciesID: species.id,
            weight: currentWeight,
            length: currentLength,
            outcome: outcome,
            stars: stars,
            coins: coins,
            isNewRecord: isNewRecord
        )

        hasFishOnHook = false
        isFishInterested = false
        currentSpecies = nil
        rhythm = nil
        lineTension = 0
        interestTimer = Float.random(in: 0.8...2.0)
        fightStartDistance = nil
        fightFlickGraceTimer = 0
    }

    private static func stars(forWeight weight: Double, in range: FishSpeciesRange) -> Int {
        let span = max(0.0001, range.max - range.min)
        let ratio = min(1, max(0, (weight - range.min) / span))
        return 1 + Int((ratio * 4).rounded())
    }

    private static func coins(baseValue: Int, stars: Int) -> Int {
        let multiplier = 0.6 + 0.1 * Double(stars)
        return max(1, Int((Double(baseValue) * multiplier).rounded()))
    }

    /// Must match `CastMeterView`'s thirds.
    private enum CastZone {
        case green
        case yellow
        case red
    }

    private var castZone: CastZone {
        let ratio = min(1, max(0, currentCastDistance / maxExpectedCastDistance))
        if ratio < 1.0 / 3.0 { return .green }
        if ratio < 2.0 / 3.0 { return .yellow }
        return .red
    }

    private var sizeRollWindow: (floor: Float, ceiling: Float) {
        switch castZone {
        case .green: return (0.0, 0.375)
        case .yellow: return (0.375, 0.875)
        case .red: return (0.625, 1.0)
        }
    }

    private static func biasedRoll(in range: FishSpeciesRange, floorRatio: Float, ceilingRatio: Float) -> Double {
        let lowRatio = Double(min(1, max(0, floorRatio)))
        let highRatio = Double(min(1, max(0, ceilingRatio)))
        let floor = range.min + (range.max - range.min) * lowRatio
        let ceiling = range.min + (range.max - range.min) * highRatio
        return Double.random(in: floor...max(floor, ceiling))
    }

    private var effectiveFishPullRate: Float {
        config.baseFishPullRate * (1 + resistance * config.pullRateResistanceMultiplier)
    }

    private var effectiveEscapeDistanceAllowance: Float {
        max(
            config.minEscapeDistanceAllowance,
            config.escapeDistanceAllowance - resistance * config.escapeAllowanceResistancePenalty
        )
    }

    private var resistance: Float {
        guard let species = currentSpecies else { return 0 }
        return Float(species.resistance) * sizeRatio
    }

    private var sizeRatio: Float {
        guard let species = currentSpecies else { return 0 }
        let minProduct = species.weightRange.min * species.lengthRange.min
        let maxProduct = species.weightRange.max * species.lengthRange.max
        let span = max(0.0001, maxProduct - minProduct)
        let product = currentWeight * currentLength
        return Float(min(1, max(0, (product - minProduct) / span)))
    }
}
