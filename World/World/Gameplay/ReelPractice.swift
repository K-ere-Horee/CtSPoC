//
//  ReelPractice.swift
//  World
//

import Shared

struct ReelPractice: Equatable {
    enum Outcome: Equatable {
        case landed
        case snapped
        case escaped
    }

    static let species = FishSpecies(
        id: "skipjack_tuna",
        name: "Practice Fish",
        weightRange: FishSpeciesRange(min: 4, max: 4),
        lengthRange: FishSpeciesRange(min: 60, max: 60),
        resistance: 0,
        fightPattern: FishFightPattern(
            reelDuration: FishSpeciesRange(min: 7, max: 7),
            bufferDuration: FishSpeciesRange(min: 5, max: 5),
            reelFactor: 0.6,
            runSpeed: 0.25,
            swerveSpeed: 1.4,
            swerveInterval: FishSpeciesRange(min: 0.9, max: 1.5),
            agility: 5
        ),
        value: 0,
        tier: .small,
        assetName: "skipjack_tuna_caught",
        authoredLength: 0.9,
        catchTarget: 0
    )

    /// Metres.
    static let startDistance: Float = 12
    private static let introduction: Float = 5
    private static let breakBetweenRounds: Float = 3

    private(set) var lastOutcome: Outcome?
    private(set) var pause = Self.introduction

    var isPaused: Bool { pause > 0 }

    mutating func advancePause(deltaTime: Float) -> Bool {
        guard isPaused else { return false }
        pause = max(0, pause - deltaTime)
        return !isPaused
    }

    mutating func endRound(_ outcome: Outcome) {
        lastOutcome = outcome
        pause = Self.breakBetweenRounds
    }
}
