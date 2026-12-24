//
//  SoundManager.swift
//  World
//
//  Low-level SFX playback. Mirrors Rod's HapticManager (Rod/Rod/Haptics/HapticManager.swift):
//  one preloaded player per primitive, no gameplay knowledge — see ADR-040.
//

import AVFoundation

@MainActor
final class SoundManager {

    enum Category {
        case ui
        case effects
        case ambience
    }

    /// rawValue matches the bundled resource's filename (without extension) under
    /// `World/World/Assets/SFX/` — both Xcode projects auto-bundle anything placed inside the
    /// synchronized `World/World/` root group, so no pbxproj resource entries are needed.
    enum Sound: String, CaseIterable {
        case uiClick = "ui_click"
        case castThrow = "cast_throw"
        case hookSplash = "hook_splash"
        case fishInterestedLoop = "fish_interested_loop"
        case fishBite = "fish_bite"
        case reelLoop = "reel_loop"
        case catchSplash = "catch_splash"
        /// Loops while `WorldViewModel.screen == .playing` (ADR-084/amendment) — gameplay's
        /// continuous background bed, alongside `reelFight` during an actual fight. See
        /// `FishingSounds.updateAmbienceLoop(active:)`.
        /// The daytime part of `ambience_lake.mp3`; that recording opens with two minutes of night
        /// crickets, which don't belong on a sunny lake.
        case ambienceLake = "ambience_shore"
        /// Leaves, lapping water and songbirds, looping together with `ambienceLake`.
        case ambienceMeadow = "ambience_meadow"
        /// Calls of the animals around the lake, see `FishingSounds.wildlifeCalled(_:pan:nearness:)`.
        case duckQuack1 = "duck_quack_1"
        case duckQuack2 = "duck_quack_2"
        case duckQuack3 = "duck_quack_3"
        case ducklingPeep1 = "duckling_peep_1"
        case ducklingPeep2 = "duckling_peep_2"
        case ducklingPeep3 = "duckling_peep_3"
        case flockCall = "flock_call"
        case heronSplash = "heron_splash"
        /// The hidden catch coming out of the water, still switched on. Noise, not music.
        case machineStatic = "machine_static"
        /// Loops while `WorldViewModel.screen` is `.mainMenu`/`.onboarding` (ADR-084) — the menu's
        /// own ambient loop, replacing `ambienceLake` there specifically (menu and gameplay each
        /// have exactly one base ambience, never both, never neither). See
        /// `FishingSounds.updateIdleLoop(active:)`.
        case idle = "idle"
        /// Loops while a fish is actually hooked (`HookPhase.fishOnHook`/`.reeling`), fading out
        /// (not cutting instantly) once the fight ends — see
        /// `FishingSounds.updateReelFightLoop(active:)`.
        case reelFight = "reel_fight"
        /// One-shot, alongside (not replacing) `catchSplash`, the moment a fish is landed — see
        /// `FishingSounds.handle(_:)`'s `.catchFish` case.
        case fishCatched = "fish_catched"

        var category: Category {
            switch self {
            case .uiClick: return .ui
            case .ambienceLake, .ambienceMeadow, .duckQuack1, .duckQuack2, .duckQuack3,
                 .ducklingPeep1, .ducklingPeep2, .ducklingPeep3, .flockCall, .heronSplash: return .ambience
            default: return .effects
            }
        }

        var fileExtension: String {
            category == .ambience ? "m4a" : "wav"
        }

        var defaultVolume: Float {
            switch self {
            case .ambienceLake: return 0.35
            case .ambienceMeadow: return 0.32
            case .duckQuack1, .duckQuack2, .duckQuack3: return 0.30
            case .ducklingPeep1, .ducklingPeep2, .ducklingPeep3: return 0.08
            case .flockCall: return 0.16
            case .heronSplash: return 0.25
            case .fishInterestedLoop, .reelLoop: return 0.5
            case .idle, .reelFight: return 0.3
            // ADR-120: cut 50% from the shared 0.85 default per direct request ("kurangi volume
            // catch_splash by 50%").
            case .catchSplash: return 0.425
            default: return 0.85
            }
        }
    }

    private var players: [Sound: AVAudioPlayer] = [:]
    private var categoryVolumeMultipliers: [Category: Float] = [.ui: 1, .effects: 1, .ambience: 1]

    init() {
        #if os(iOS)
        configureAudioSession()
        #endif
        preloadPlayers()
    }

    #if os(iOS)
    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
    }
    #endif

    private func preloadPlayers() {
        for sound in Sound.allCases {
            guard let url = Bundle.main.url(forResource: sound.rawValue, withExtension: sound.fileExtension) else {
                continue
            }
            guard let player = try? AVAudioPlayer(contentsOf: url) else { continue }
            player.volume = sound.defaultVolume
            player.prepareToPlay()
            players[sound] = player
        }
    }

    private func effectiveVolume(for sound: Sound) -> Float {
        sound.defaultVolume * (categoryVolumeMultipliers[sound.category] ?? 1)
    }

    /// Plays a one-shot from the start, retriggering it if it's already mid-playback — sufficient
    /// here since no one-shot in the gameplay mapping needs true overlapping instances (see
    /// ADR-040).
    ///
    /// `volumeOverride`, when set, replaces the normal `effectiveVolume(for:)` computation outright
    /// (category multiplier included) for this one playback — used by the catch cutscene (ADR-122)
    /// to duck `catchSplash` below its own `defaultVolume` without adding a second persistent
    /// per-sound volume knob.
    ///
    /// `pan` runs from -1 (left) to 1 (right).
    func play(_ sound: Sound, volumeOverride: Float? = nil, pan: Float = 0) {
        guard let player = players[sound] else { return }
        player.numberOfLoops = 0
        player.volume = volumeOverride ?? effectiveVolume(for: sound)
        player.pan = pan
        player.currentTime = 0
        player.play()
    }

    /// Idempotent — calling this while the loop is already playing is a no-op.
    func startLoop(_ sound: Sound) {
        guard let player = players[sound] else { return }
        guard !player.isPlaying else { return }
        player.numberOfLoops = -1
        player.volume = effectiveVolume(for: sound)
        // Every catch stops the ambience. Coming back at a random point keeps the same bird from
        // singing after each fish.
        if sound.category == .ambience { player.currentTime = .random(in: 0..<max(player.duration, 1)) }
        player.play()
    }

    /// `fadeDuration` (seconds) > 0 ramps the volume down smoothly before actually stopping,
    /// instead of cutting the loop instantly — used for `reelFight`, which should fade out rather
    /// than abruptly cut off the instant a fight ends. The player's volume is restored to its
    /// normal effective volume once stopped, so the next `startLoop` isn't silently silent.
    func stopLoop(_ sound: Sound, fadeDuration: TimeInterval = 0) {
        guard let player = players[sound], player.isPlaying else { return }
        guard fadeDuration > 0 else {
            player.stop()
            player.currentTime = 0
            return
        }
        let restoreVolume = effectiveVolume(for: sound)
        player.setVolume(0, fadeDuration: fadeDuration)
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(fadeDuration))
            player.stop()
            player.currentTime = 0
            player.volume = restoreVolume
        }
    }

    func stopAllLoops() {
        for sound in Sound.allCases where sound.category != .ui {
            stopLoop(sound)
        }
    }

    func setVolume(_ volume: Float, for category: Category) {
        categoryVolumeMultipliers[category] = volume
        for sound in Sound.allCases where sound.category == category {
            players[sound]?.volume = effectiveVolume(for: sound)
        }
    }
}
