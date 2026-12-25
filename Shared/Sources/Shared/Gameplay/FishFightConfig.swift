//
//  FishFightConfig.swift
//  Shared
//

import Foundation

public struct FishFightConfig: Codable, Sendable, Equatable {

    // MARK: Line tension

    /// 0 = slack, 1 = snaps.
    public var initialTension: Float
    /// Tension/sec.
    public var baseFishPullRate: Float
    /// Tension/sec at full reel speed.
    public var baseReelTensionRate: Float
    public var pullRateResistanceMultiplier: Float

    // MARK: Tug-of-war and distance escape

    /// m/s.
    public var basePullSpeed: Float
    public var pullSpeedResistanceMultiplier: Float
    /// Metres of extra line before the fish escapes.
    public var escapeDistanceAllowance: Float
    public var escapeAllowanceResistancePenalty: Float
    public var minEscapeDistanceAllowance: Float

    // MARK: Reel moments and buffers (`FishFightRhythm`, species with a `FishFightPattern` only)

    /// Seconds.
    public var reelReactionTime: Float
    /// Reel speed (0...1) that adds no tension.
    public var effortlessReelSpeed: Float
    /// Per reel moment, per unit of speed above `effortlessReelSpeed`.
    public var tensionBuildUp: Float
    /// Tension/sec.
    public var slackRate: Float
    public var relaxedTension: Float
    /// Tension/sec.
    public var bufferRecoveryRate: Float
    public var bufferReelFactor: Float

    // MARK: Fight flick

    public var fightFlickRelief: Float
    /// Seconds. The hook-set flick's follow-through must not count.
    public var fightFlickGraceDuration: Float

    // MARK: Bite window

    public var biteWindowDuration: Float
    public var maxBiteAttempts: Int
    public var biteRetryMinInterval: Float
    public var biteRetryMaxInterval: Float

    // MARK: Tension-scaled reel pull speed (risk/reward)

    /// Must match `LineTensionView`.
    public var reelSpeedSafeTension: Float
    /// Must match `LineTensionView`.
    public var reelSpeedDangerTension: Float
    /// m/s at full reel speed.
    public var reelPullSpeedSafe: Float
    /// m/s at full reel speed.
    public var reelPullSpeedDanger: Float
    public var reelSpeedResistanceDrag: Float
    public var minimumReelSpeedFactor: Float

    // MARK: Tension bands (Rod haptic rhythm)

    public var tensionBandMediumThreshold: Float
    public var tensionBandHighThreshold: Float

    public var lowBandInterval: TimeInterval
    public var mediumBandInterval: TimeInterval
    public var highBandInterval: TimeInterval
    public var lowBandIntensity: Float
    public var mediumBandIntensity: Float
    public var highBandIntensity: Float
    public var lowBandSharpness: Float
    public var mediumBandSharpness: Float
    public var highBandSharpness: Float

    public init(
        initialTension: Float = 0.5,
        baseFishPullRate: Float = 0.13,
        baseReelTensionRate: Float = 0.6,
        pullRateResistanceMultiplier: Float = 3.0,
        basePullSpeed: Float = 0.28125,
        pullSpeedResistanceMultiplier: Float = 2.6,
        escapeDistanceAllowance: Float = 6.0,
        escapeAllowanceResistancePenalty: Float = 3.5,
        minEscapeDistanceAllowance: Float = 2.0,
        reelReactionTime: Float = 1,
        effortlessReelSpeed: Float = 0.3,
        tensionBuildUp: Float = 1.67,
        slackRate: Float = 0.08,
        relaxedTension: Float = 0.35,
        bufferRecoveryRate: Float = 0.3,
        bufferReelFactor: Float = 0.1,
        fightFlickRelief: Float = 0.15,
        fightFlickGraceDuration: Float = 1.0,
        biteWindowDuration: Float = 1.5,
        maxBiteAttempts: Int = 3,
        biteRetryMinInterval: Float = 0.8,
        biteRetryMaxInterval: Float = 1.6,
        reelSpeedSafeTension: Float = 0.7,
        reelSpeedDangerTension: Float = 0.85,
        reelPullSpeedSafe: Float = 3.0,
        reelPullSpeedDanger: Float = 5.0,
        reelSpeedResistanceDrag: Float = 0.45,
        minimumReelSpeedFactor: Float = 0.5,
        tensionBandMediumThreshold: Float = 0.55,
        tensionBandHighThreshold: Float = 0.8,
        lowBandInterval: TimeInterval = 0.5,
        mediumBandInterval: TimeInterval = 0.28,
        highBandInterval: TimeInterval = 0.11,
        lowBandIntensity: Float = 1.0,
        mediumBandIntensity: Float = 1.0,
        highBandIntensity: Float = 1.0,
        lowBandSharpness: Float = 0.4,
        mediumBandSharpness: Float = 0.55,
        highBandSharpness: Float = 0.75
    ) {
        self.initialTension = initialTension
        self.baseFishPullRate = baseFishPullRate
        self.baseReelTensionRate = baseReelTensionRate
        self.pullRateResistanceMultiplier = pullRateResistanceMultiplier
        self.basePullSpeed = basePullSpeed
        self.pullSpeedResistanceMultiplier = pullSpeedResistanceMultiplier
        self.escapeDistanceAllowance = escapeDistanceAllowance
        self.escapeAllowanceResistancePenalty = escapeAllowanceResistancePenalty
        self.minEscapeDistanceAllowance = minEscapeDistanceAllowance
        self.reelReactionTime = reelReactionTime
        self.effortlessReelSpeed = effortlessReelSpeed
        self.tensionBuildUp = tensionBuildUp
        self.slackRate = slackRate
        self.relaxedTension = relaxedTension
        self.bufferRecoveryRate = bufferRecoveryRate
        self.bufferReelFactor = bufferReelFactor
        self.fightFlickRelief = fightFlickRelief
        self.fightFlickGraceDuration = fightFlickGraceDuration
        self.biteWindowDuration = biteWindowDuration
        self.maxBiteAttempts = maxBiteAttempts
        self.biteRetryMinInterval = biteRetryMinInterval
        self.biteRetryMaxInterval = biteRetryMaxInterval
        self.reelSpeedSafeTension = reelSpeedSafeTension
        self.reelSpeedDangerTension = reelSpeedDangerTension
        self.reelPullSpeedSafe = reelPullSpeedSafe
        self.reelPullSpeedDanger = reelPullSpeedDanger
        self.reelSpeedResistanceDrag = reelSpeedResistanceDrag
        self.minimumReelSpeedFactor = minimumReelSpeedFactor
        self.tensionBandMediumThreshold = tensionBandMediumThreshold
        self.tensionBandHighThreshold = tensionBandHighThreshold
        self.lowBandInterval = lowBandInterval
        self.mediumBandInterval = mediumBandInterval
        self.highBandInterval = highBandInterval
        self.lowBandIntensity = lowBandIntensity
        self.mediumBandIntensity = mediumBandIntensity
        self.highBandIntensity = highBandIntensity
        self.lowBandSharpness = lowBandSharpness
        self.mediumBandSharpness = mediumBandSharpness
        self.highBandSharpness = highBandSharpness
    }
}
