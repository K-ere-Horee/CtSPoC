//
//  SoundManager.swift
//  World
//

import AVFoundation

@MainActor
final class SoundManager {

    enum Category {
        case ui
        case effects
        case ambience
    }

    /// Raw values are file names in `Assets/SFX/`.
    enum Sound: String, CaseIterable {
        case uiClick = "ui_click"
        case castThrow = "cast_throw"
        case hookSplash = "hook_splash"
        case fishInterestedLoop = "fish_interested_loop"
        case fishBite = "fish_bite"
        case reelLoop = "reel_loop"
        case catchSplash = "catch_splash"
        case ambienceLake = "ambience_shore"
        case ambienceMeadow = "ambience_meadow"
        case duckQuack1 = "duck_quack_1"
        case duckQuack2 = "duck_quack_2"
        case duckQuack3 = "duck_quack_3"
        case ducklingPeep1 = "duckling_peep_1"
        case ducklingPeep2 = "duckling_peep_2"
        case ducklingPeep3 = "duckling_peep_3"
        case flockCall = "flock_call"
        case heronSplash = "heron_splash"
        case machineStatic = "machine_static"
        case idle = "idle"
        case reelFight = "reel_fight"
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

    func play(_ sound: Sound, volumeOverride: Float? = nil, pan: Float = 0) {
        guard let player = players[sound] else { return }
        player.numberOfLoops = 0
        player.volume = volumeOverride ?? effectiveVolume(for: sound)
        player.pan = pan
        player.currentTime = 0
        player.play()
    }

    func startLoop(_ sound: Sound) {
        guard let player = players[sound] else { return }
        guard !player.isPlaying else { return }
        player.numberOfLoops = -1
        player.volume = effectiveVolume(for: sound)
        // Random start, so the same bird doesn't sing after every catch.
        if sound.category == .ambience { player.currentTime = .random(in: 0..<max(player.duration, 1)) }
        player.play()
    }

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
