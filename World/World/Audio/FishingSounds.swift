//
//  FishingSounds.swift
//  World
//

import Foundation
import Shared

@MainActor
final class FishingSounds {

    private static let reelFightFadeDuration: TimeInterval = 1.5

    private static let catchSplashCutsceneVolume: Float = 0.17

    private let sounds: SoundManager
    private var isReelLoopActive = false
    private var isAmbienceLoopActive = false
    private var isIdleLoopActive = false
    private var isReelFightLoopActive = false
    private var isDuckedForCatchCutscene = false

    init(sounds: SoundManager) {
        self.sounds = sounds
    }

    func handle(_ event: FishingEvent) {
        switch event {
        case .cast, .reelTick:
            break
        case .hookSplash:
            sounds.play(.hookSplash)
        case .fishInterested:
            sounds.startLoop(.fishInterestedLoop)
        case .fishBite:
            sounds.stopLoop(.fishInterestedLoop)
            sounds.play(.fishBite)
        case .fishEscaped, .lineBreak:
            // No escape sound yet.
            sounds.stopLoop(.fishInterestedLoop)
            sounds.stopLoop(.reelLoop)
            sounds.play(.hookSplash)
        case .catchFish:
            sounds.play(.catchSplash, volumeOverride: Self.catchSplashCutsceneVolume)
            sounds.play(.fishCatched)
        case .reelTensionLow, .reelTensionMedium, .reelTensionHigh:
            break
        case .fightFlick:
            break
        case .biteAlert, .hookSet:
            break
        case .reelMoment, .practiceRequested, .practiceFinished, .fishLogOpened, .fishLogClosed:
            break
        case .fishGaveUp:
            sounds.stopLoop(.fishInterestedLoop)
        }
    }

    func castLaunched() {
        sounds.play(.castThrow)
    }

    func uiClick() {
        sounds.play(.uiClick)
    }

    func updateReelLoop(active: Bool) {
        guard !isDuckedForCatchCutscene else { return }
        guard active != isReelLoopActive else { return }
        isReelLoopActive = active
        if active {
            sounds.startLoop(.reelLoop)
        } else {
            sounds.stopLoop(.reelLoop)
        }
    }

    func updateAmbienceLoop(active: Bool) {
        guard !isDuckedForCatchCutscene else { return }
        guard active != isAmbienceLoopActive else { return }
        isAmbienceLoopActive = active
        if active {
            sounds.startLoop(.ambienceLake)
            sounds.startLoop(.ambienceMeadow)
        } else {
            sounds.stopLoop(.ambienceLake)
            sounds.stopLoop(.ambienceMeadow)
        }
    }

    func machineArmed() { sounds.play(.uiClick) }

    func machineCaught() { sounds.play(.machineStatic) }

    func wildlifeCalled(_ call: WildlifeCall, pan: Float, nearness: Float) {
        guard isAmbienceLoopActive else { return }
        let variants: [SoundManager.Sound] = switch call {
        case .quack: [.duckQuack1, .duckQuack2, .duckQuack3]
        case .peep: [.ducklingPeep1, .ducklingPeep2, .ducklingPeep3]
        case .flock: [.flockCall]
        case .splash: [.heronSplash]
        }
        guard let sound = variants.randomElement() else { return }
        sounds.play(sound, volumeOverride: sound.defaultVolume * nearness, pan: pan)
    }

    func updateIdleLoop(active: Bool) {
        guard !isDuckedForCatchCutscene else { return }
        guard active != isIdleLoopActive else { return }
        isIdleLoopActive = active
        if active {
            sounds.startLoop(.idle)
        } else {
            sounds.stopLoop(.idle)
        }
    }

    func updateReelFightLoop(active: Bool) {
        guard !isDuckedForCatchCutscene else { return }
        guard active != isReelFightLoopActive else { return }
        isReelFightLoopActive = active
        if active {
            sounds.startLoop(.reelFight)
        } else {
            sounds.stopLoop(.reelFight, fadeDuration: Self.reelFightFadeDuration)
        }
    }

    func handlePhaseChange(_ phase: HookPhase) {
        if phase != .hookInWater {
            sounds.stopLoop(.fishInterestedLoop)
        }
        if !phase.allowsReeling {
            sounds.stopLoop(.reelLoop)
            isReelLoopActive = false
        }
        if !phase.isFight {
            sounds.stopLoop(.reelFight)
            isReelFightLoopActive = false
        }
    }

    func stopAll() {
        sounds.stopAllLoops()
        isReelLoopActive = false
        isAmbienceLoopActive = false
        isIdleLoopActive = false
        isReelFightLoopActive = false
        isDuckedForCatchCutscene = false
    }

    func catchCutsceneBegan() {
        isDuckedForCatchCutscene = true
        sounds.stopAllLoops()
        isReelLoopActive = false
        isAmbienceLoopActive = false
        isIdleLoopActive = false
        isReelFightLoopActive = false
    }

    func catchCutsceneEnded() {
        isDuckedForCatchCutscene = false
    }
}
