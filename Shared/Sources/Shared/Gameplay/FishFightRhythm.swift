//
//  FishFightRhythm.swift
//  Shared
//

import Foundation

public struct FishFightRhythm: Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        /// Reel too fast: snaps. Don't reel: escapes.
        case reel
        /// Safe: the line can't snap.
        case buffer
    }

    private static let openingDuration: Float = 1.5
    private static let appearDuration: Float = 0.15
    private static let fadeDuration: Float = 1.5

    public private(set) var phase = Phase.buffer
    /// m/s, positive to the right.
    public private(set) var sidewaysVelocity: Float = 0

    private let pattern: FishFightPattern
    private let config: FishFightConfig
    /// 0 = smallest of its species, 1 = largest.
    private let sizeRatio: Float
    private var duration = Self.openingDuration
    private var elapsed: Float = 0
    private var swerveDirection: Float
    private var swerveTimer: Float = 0

    public init(pattern: FishFightPattern, sizeRatio: Float, config: FishFightConfig = FishFightConfig()) {
        self.pattern = pattern
        self.config = config
        self.sizeRatio = min(1, max(0, sizeRatio))
        swerveDirection = Bool.random() ? 1 : -1
    }

    public var reelCue: Float {
        guard phase == .reel else { return 0 }
        return max(0, min(1, elapsed / Self.appearDuration, (duration - elapsed) / Self.fadeDuration))
    }

    public var pullSpeed: Float { phase == .buffer ? pattern.runSpeed * strength : 0 }

    public var reelFactor: Float { phase == .buffer ? config.bufferReelFactor : pattern.reelFactor }

    public var turn: Float { min(1, max(-1, sidewaysVelocity / (pattern.swerveSpeed * strength))) }

    private var strength: Float { 0.8 + 0.4 * sizeRatio }

    /// `laneEdge`: -1 left edge, 1 right edge, 0 inside.
    public mutating func advance(deltaTime: Float, laneEdge: Float) {
        elapsed += deltaTime
        if elapsed >= duration { begin(phase == .reel ? .buffer : .reel) }

        swerveTimer -= deltaTime
        if swerveTimer <= 0 {
            swerveDirection.negate()
            swerveTimer = Float(pattern.swerveInterval.randomValue())
        }
        if laneEdge != 0 { swerveDirection = -laneEdge }

        let effort: Float = phase == .buffer ? 1 : 0.35
        let target = swerveDirection * pattern.swerveSpeed * strength * effort
        sidewaysVelocity += (target - sidewaysVelocity) * (1 - exp(-pattern.agility * deltaTime))
    }

    public func tension(after tension: Float, isReeling: Bool, reelSpeed: Float, deltaTime: Float) -> Float {
        guard phase == .reel else {
            let step = config.bufferRecoveryRate * deltaTime
            let target = config.relaxedTension
            return tension > target ? max(target, tension - step) : min(target, tension + step)
        }
        if isReeling {
            let build = (reelSpeed - config.effortlessReelSpeed) * config.tensionBuildUp / duration
            return min(1, max(0, tension + build * deltaTime))
        }
        guard elapsed >= config.reelReactionTime else { return tension }
        return max(0, tension - config.slackRate * deltaTime)
    }

    private mutating func begin(_ next: Phase) {
        phase = next
        elapsed = 0
        switch next {
        case .reel:
            let range = pattern.reelDuration
            duration = Float(range.min) + Float(range.max - range.min) * sizeRatio
        case .buffer:
            duration = Float(pattern.bufferDuration.randomValue())
        }
    }
}
