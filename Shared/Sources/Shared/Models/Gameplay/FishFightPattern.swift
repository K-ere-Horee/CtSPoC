//
//  FishFightPattern.swift
//  Shared
//

public struct FishFightPattern: Codable, Sendable, Equatable {
    /// Seconds, by fish size.
    public let reelDuration: FishSpeciesRange
    /// Seconds, random.
    public let bufferDuration: FishSpeciesRange
    /// Lower for heavier fish.
    public let reelFactor: Float
    /// m/s.
    public let runSpeed: Float
    /// m/s.
    public let swerveSpeed: Float
    /// Seconds, random.
    public let swerveInterval: FishSpeciesRange
    /// 1/seconds.
    public let agility: Float

    public init(
        reelDuration: FishSpeciesRange, bufferDuration: FishSpeciesRange, reelFactor: Float, runSpeed: Float,
        swerveSpeed: Float, swerveInterval: FishSpeciesRange, agility: Float
    ) {
        self.reelDuration = reelDuration
        self.bufferDuration = bufferDuration
        self.reelFactor = reelFactor
        self.runSpeed = runSpeed
        self.swerveSpeed = swerveSpeed
        self.swerveInterval = swerveInterval
        self.agility = agility
    }

    public static let darting = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 9, max: 15),
        bufferDuration: FishSpeciesRange(min: 5, max: 7),
        reelFactor: 0.5,
        runSpeed: 0.3,
        swerveSpeed: 2.6,
        swerveInterval: FishSpeciesRange(min: 0.45, max: 0.9),
        agility: 9
    )

    public static let heavy = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 16, max: 30),
        bufferDuration: FishSpeciesRange(min: 7, max: 10),
        reelFactor: 0.35,
        runSpeed: 0.22,
        swerveSpeed: 1.0,
        swerveInterval: FishSpeciesRange(min: 1.8, max: 3.2),
        agility: 2
    )

    public static let stubborn = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 8, max: 12),
        bufferDuration: FishSpeciesRange(min: 5, max: 6),
        reelFactor: 0.55,
        runSpeed: 0.2,
        swerveSpeed: 1.2,
        swerveInterval: FishSpeciesRange(min: 0.9, max: 1.6),
        agility: 4
    )

    public static let charging = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 11, max: 18),
        bufferDuration: FishSpeciesRange(min: 5, max: 8),
        reelFactor: 0.45,
        runSpeed: 0.4,
        swerveSpeed: 2.8,
        swerveInterval: FishSpeciesRange(min: 0.9, max: 1.8),
        agility: 7
    )

    public static let circling = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 12, max: 20),
        bufferDuration: FishSpeciesRange(min: 6, max: 8),
        reelFactor: 0.45,
        runSpeed: 0.35,
        swerveSpeed: 2.4,
        swerveInterval: FishSpeciesRange(min: 1.4, max: 2.4),
        agility: 4
    )

    public static let powering = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 18, max: 30),
        bufferDuration: FishSpeciesRange(min: 7, max: 10),
        reelFactor: 0.4,
        runSpeed: 0.35,
        swerveSpeed: 1.9,
        swerveInterval: FishSpeciesRange(min: 1.6, max: 2.8),
        agility: 3
    )

    public static let thrashing = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 18, max: 28),
        bufferDuration: FishSpeciesRange(min: 6, max: 9),
        reelFactor: 0.4,
        runSpeed: 0.4,
        swerveSpeed: 3.2,
        swerveInterval: FishSpeciesRange(min: 0.5, max: 1.3),
        agility: 8
    )

    public static let erratic = FishFightPattern(
        reelDuration: FishSpeciesRange(min: 20, max: 30),
        bufferDuration: FishSpeciesRange(min: 5, max: 7),
        reelFactor: 0.35,
        runSpeed: 0.45,
        swerveSpeed: 3.6,
        swerveInterval: FishSpeciesRange(min: 0.3, max: 1.6),
        agility: 10
    )
}
