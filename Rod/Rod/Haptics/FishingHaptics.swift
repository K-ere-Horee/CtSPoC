//
//  FishingHaptics.swift
//  Rod
//  Created by Calzy Akmal Indyramdhani on 17/07/26.
//

import Foundation
import Shared

final class FishingHaptics {

    enum FightBand {
        case low
        case medium
        case high
    }

    private let haptics: HapticManager
    private let config: FishFightConfig
    private var lastReelTick = Date.distantPast
    private var lastInterestPulse = Date.distantPast
    private var lastFightPulse = Date.distantPast
    private var lastBiteAlertPulse = Date.distantPast
    private(set) var isFishInterested = false
    private(set) var fightBand: FightBand?
    private(set) var isBiteAlertActive = false

    private let interestPulseInterval: TimeInterval = 1.1
    private let biteAlertPulseInterval: TimeInterval = 0.4

    init(haptics: HapticManager = HapticManager(), config: FishFightConfig = FishFightConfig()) {
        self.haptics = haptics
        self.config = config
    }

    func calibrationAdvanced(to step: CalibrationStep) {
        step == .complete ? haptics.catchFish() : haptics.reelTick()
    }

    private func parameters(for band: FightBand) -> (interval: TimeInterval, intensity: Float, sharpness: Float) {
        switch band {
        case .low:
            return (config.lowBandInterval, config.lowBandIntensity, config.lowBandSharpness)
        case .medium:
            return (config.mediumBandInterval, config.mediumBandIntensity, config.mediumBandSharpness)
        case .high:
            return (config.highBandInterval, config.highBandIntensity, config.highBandSharpness)
        }
    }

    func handle(_ event: FishingEvent) {
        switch event {
        case .cast:
            fightBand = nil
            haptics.cast()
        case .hookSplash:
            fightBand = nil
            haptics.splash()
        case .reelTick:
            haptics.reelTick()
        case .fishInterested:
            isFishInterested = true
            lastInterestPulse = Date()
            haptics.fishInterested()
        case .fishBite:
            isFishInterested = false
            isBiteAlertActive = false
            haptics.fishBite()
        case .fishEscaped:
            isFishInterested = false
            fightBand = nil
            haptics.fishEscaped()
        case .lineBreak:
            isFishInterested = false
            fightBand = nil
            haptics.lineBreak()
        case .catchFish:
            isFishInterested = false
            fightBand = nil
            haptics.catchFish()
        case .reelTensionLow:
            isFishInterested = false
            fightBand = .low
        case .reelTensionMedium:
            isFishInterested = false
            fightBand = .medium
        case .reelTensionHigh:
            isFishInterested = false
            fightBand = .high
        case .fightFlick:
            // Rod -> World only.
            break
        case .biteAlert:
            isFishInterested = false
            isBiteAlertActive = true
            lastBiteAlertPulse = Date()
            haptics.biteAlert()
        case .hookSet:
            // Rod -> World only.
            break
        case .reelMoment:
            haptics.fishBite()
        case .practiceRequested, .practiceFinished, .fishLogOpened, .fishLogClosed:
            // Rod -> World only.
            break
        case .fishGaveUp:
            isBiteAlertActive = false
            haptics.fishGaveUp()
        }
    }

    func reelTick(reelSpeed: Float, now: Date = Date()) {
        guard reelSpeed > 0 else { return }

        let interval = max(0.06, 0.25 - TimeInterval(reelSpeed) * 0.16)
        guard now.timeIntervalSince(lastReelTick) >= interval else { return }

        lastReelTick = now
        haptics.reelTick()
    }

    /// Call on every motion sample; throttles itself.
    func interestPulse(now: Date = Date()) {
        guard isFishInterested else { return }
        guard now.timeIntervalSince(lastInterestPulse) >= interestPulseInterval else { return }

        lastInterestPulse = now
        haptics.fishInterested()
    }

    /// Call on every motion sample; throttles itself.
    func fightPulse(now: Date = Date()) {
        guard let fightBand else { return }
        let params = parameters(for: fightBand)
        guard now.timeIntervalSince(lastFightPulse) >= params.interval else { return }

        lastFightPulse = now
        haptics.fightTick(intensity: params.intensity, sharpness: params.sharpness)
    }

    /// Call on every motion sample; throttles itself.
    func biteAlertPulse(now: Date = Date()) {
        guard isBiteAlertActive else { return }
        guard now.timeIntervalSince(lastBiteAlertPulse) >= biteAlertPulseInterval else { return }

        lastBiteAlertPulse = now
        haptics.biteAlert()
    }

    func stopInterest() {
        isFishInterested = false
    }

    func stopBiteAlert() {
        isBiteAlertActive = false
    }

    func stopFight() {
        fightBand = nil
    }
}
