//
//  RodMotionInterpreter.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 15/07/26.
//

import Foundation

public struct RodMotionInput: Sendable, Equatable {
    public let timestamp: TimeInterval
    public let pitch: Double
    public let roll: Double
    public let yaw: Double
    public let accelerationZ: Double
    public let rotationRateMagnitude: Double

    public init(
        timestamp: TimeInterval,
        pitch: Double,
        roll: Double,
        yaw: Double,
        rotationRateMagnitude: Double,
        accelerationZ: Double = 0
    ) {
        self.timestamp = timestamp
        self.pitch = pitch
        self.roll = roll
        self.yaw = yaw
        self.accelerationZ = accelerationZ
        self.rotationRateMagnitude = rotationRateMagnitude
    }
}

public enum RodMotionPhase: String, Codable, Sendable, Equatable {
    case invalid
    case idle
    case backswing
    case charging
    case forwardSwing
    case release
    case followThrough
    case casting
    case reeling
}

public struct RodMotionInterpretation: Sendable, Equatable {
    public let pose: RodMotionPose
    public let orientation: RodOrientation
    public let isPoseValid: Bool
    public let phase: RodMotionPhase
    public let action: RodAction
    public let reelSpeed: Float
    public let castPower: Float
    public let castHoldDuration: TimeInterval
    public let debug: MotionDebugDecision
    public let castSnapshot: CastSnapshot?

    public init(
        pose: RodMotionPose,
        orientation: RodOrientation,
        isPoseValid: Bool,
        phase: RodMotionPhase,
        action: RodAction,
        reelSpeed: Float,
        castPower: Float = 0,
        castHoldDuration: TimeInterval = 0,
        debug: MotionDebugDecision
        , castSnapshot: CastSnapshot? = nil
    ) {
        self.pose = pose
        self.orientation = orientation
        self.isPoseValid = isPoseValid
        self.phase = phase
        self.action = action
        self.reelSpeed = reelSpeed
        self.castPower = castPower
        self.castHoldDuration = castHoldDuration
        self.debug = debug
        self.castSnapshot = castSnapshot
    }
}

public final class RodMotionInterpreter {
    public var profile: MotionProfile

    private var previousClassification: Classification = .idle
    private var castEndsAt: TimeInterval = 0
    private var hasIdleReference = false
    private var tracker = RodPoseTracker()
    private var previousCastPhase: RodMotionPhase = .idle
    private var releasedCastPower: Float = 0
    private var castHoldStartTimestamp: TimeInterval?
    /// Must match `CastConfig.oscillationPeriod`.
    private let oscillationPeriod: TimeInterval = 3.5
    private var releasedHoldDuration: TimeInterval = 0

    private enum Classification: String {
        case idle
        case cast
        case reel
    }

    public init(profile: MotionProfile = MotionProfile()) {
        self.profile = profile
    }

    public func updateProfile(_ profile: MotionProfile) {
        self.profile = profile
        previousClassification = .idle
        castEndsAt = 0
        previousCastPhase = .idle
        releasedCastPower = 0
        castHoldStartTimestamp = nil
        hasIdleReference = profile.isComplete
        tracker = RodPoseTracker()
    }

    public func setIdlePose(_ pose: MotionPose) {
        profile.idlePose = pose
        hasIdleReference = true
        tracker = RodPoseTracker()
        previousClassification = .idle
        castEndsAt = 0
        previousCastPhase = .idle
        releasedCastPower = 0
        castHoldStartTimestamp = nil
    }

    /// CoreMotion's yaw zero changes every session.
    public func recenterYaw(on yaw: Double) {
        let offset = yaw - profile.idlePose.yaw
        func turned(_ pose: MotionPose) -> MotionPose {
            MotionPose(pitch: pose.pitch, roll: pose.roll, yaw: MotionPose.wrapped(pose.yaw + offset))
        }
        profile.idlePose = turned(profile.idlePose)
        profile.castPose = turned(profile.castPose)
        profile.reelPose = turned(profile.reelPose)
        tracker = RodPoseTracker()
    }

    public func interpret(_ input: RodMotionInput, isCastingArmed: Bool) -> RodMotionInterpretation {
        let current = MotionPose(pitch: input.pitch, roll: input.roll, yaw: input.yaw)

        guard hasIdleReference else {
            return result(pose: current, orientation: .identity, phase: .invalid, action: .idle, reelSpeed: 0, castPower: 0, debug: emptyDebug)
        }

        tracker.update(with: input, idle: profile.idlePose)
        let orientation = tracker.orientation

        guard profile.isComplete else {
            return result(pose: relativePose(from: current), orientation: orientation, phase: .invalid, action: .idle, reelSpeed: 0, castPower: 0, debug: emptyDebug)
        }

        let distances = distances(from: current)
        let classification = distances.minimum
        let debug = MotionDebugDecision(
            pitchDelta: distances.idle,
            requiredPitchDelta: distances.cast,
            forwardAcceleration: input.accelerationZ,
            requiredForwardAcceleration: profile.castAcceleration,
            cooldownRemaining: max(0, castEndsAt - input.timestamp),
            passedPitchCheck: classification == .cast,
            passedForwardCheck: input.accelerationZ * profile.castAccelerationSign >= profile.castAcceleration,
            passedCooldownCheck: input.timestamp >= castEndsAt,
            idleDistance: distances.idle,
            castDistance: distances.cast,
            reelDistance: distances.reel,
            selectedPose: classification.rawValue
        )

        // The only place a cast attempt resets; a jittery pose must not.
        if !isCastingArmed {
            castHoldStartTimestamp = nil
        } else {
            castEndsAt = input.timestamp
        }

        if input.timestamp < castEndsAt {
            return result(pose: relativePose(from: current), orientation: orientation, phase: .followThrough, action: .casting, reelSpeed: 0, castPower: releasedCastPower, castHoldDuration: releasedHoldDuration, debug: debug)
        }

        if isCastingArmed {
            let isFreshCastEntry = previousClassification != .cast
            if castHoldStartTimestamp == nil {
                castHoldStartTimestamp = input.timestamp
            }
            let holdDuration = input.timestamp - castHoldStartTimestamp!

            // Must match `CastResolver.resolve(_:)`.
            let oscillationPhase = holdDuration * 2 * Double.pi / max(oscillationPeriod, 0.001)
            let castPower = Float((1 - cos(oscillationPhase)) / 2)

            let forwardMotion = !tracker.isPullingBack
                && input.accelerationZ * profile.castAccelerationSign >= profile.castAcceleration
            let backswing = input.accelerationZ * profile.castAccelerationSign < -profile.castAcceleration
            let wasReleased = previousCastPhase == .release
            let phase: RodMotionPhase = backswing
                ? .backswing
                : forwardMotion ? .release : (castPower > 0.05 ? .charging : .forwardSwing)
            previousClassification = .cast
            previousCastPhase = phase
            if forwardMotion && (isFreshCastEntry || !wasReleased) {
                castEndsAt = input.timestamp + profile.castDuration
                releasedCastPower = castPower
                releasedHoldDuration = holdDuration
                return result(pose: relativePose(from: current), orientation: orientation, phase: .release, action: .casting, reelSpeed: 0, castPower: castPower, castHoldDuration: holdDuration, debug: debug, castSnapshot: snapshot(input: input, orientation: orientation, holdDuration: holdDuration))
            }
            return result(pose: relativePose(from: current), orientation: orientation, phase: phase, action: .idle, reelSpeed: 0, castPower: castPower, castHoldDuration: holdDuration, debug: debug)
        }

        switch classification {
        case .cast:
            previousClassification = .idle
            previousCastPhase = .idle
            return result(pose: relativePose(from: current), orientation: orientation, phase: .idle, action: .idle, reelSpeed: 0, castPower: 0, debug: debug)
        case .reel:
            previousClassification = classification
            guard input.rotationRateMagnitude >= profile.reelRotationRate else { break }
            let minRate = profile.reelRotationRate
            let maxRate = max(profile.reelFullRotationRate, minRate + 0.05)
            let speed = Float(min(1, max(0, (input.rotationRateMagnitude - minRate) / (maxRate - minRate))))
            previousCastPhase = .idle
            return result(pose: relativePose(from: current), orientation: orientation, phase: .reeling, action: .reeling, reelSpeed: speed, castPower: 0, debug: debug)
        case .idle:
            previousClassification = classification
        }

        return result(
            pose: relativePose(from: current),
            orientation: orientation,
            phase: classification == .idle ? .idle : .invalid,
            action: .idle,
            reelSpeed: 0,
            castPower: 0,
            debug: debug
        )
    }

    private var emptyDebug: MotionDebugDecision {
        MotionDebugDecision(
            pitchDelta: 0,
            requiredPitchDelta: 0,
            forwardAcceleration: 0,
            requiredForwardAcceleration: 0,
            cooldownRemaining: 0,
            passedPitchCheck: false,
            passedForwardCheck: false,
            passedCooldownCheck: false
        )
    }

    private func distances(from current: MotionPose) -> (idle: Double, cast: Double, reel: Double, minimum: Classification) {
        let idle = current.distance(to: profile.idlePose)
        let cast = current.distance(to: profile.castPose)
        let reel = current.distance(to: profile.reelPose)
        if idle <= cast && idle <= reel { return (idle, cast, reel, .idle) }
        if cast <= reel { return (idle, cast, reel, .cast) }
        return (idle, cast, reel, .reel)
    }

    private func relativePose(from current: MotionPose) -> MotionPose {
        MotionPose(
            pitch: MotionPose.wrapped(current.pitch - profile.idlePose.pitch),
            roll: MotionPose.wrapped(current.roll - profile.idlePose.roll),
            yaw: MotionPose.wrapped(current.yaw - profile.idlePose.yaw)
        )
    }

    private func result(
        pose: MotionPose,
        orientation: RodOrientation,
        phase: RodMotionPhase,
        action: RodAction,
        reelSpeed: Float,
        castPower: Float = 0,
        castHoldDuration: TimeInterval = 0,
        debug: MotionDebugDecision
        , castSnapshot: CastSnapshot? = nil
    ) -> RodMotionInterpretation {
        RodMotionInterpretation(pose: pose, orientation: orientation, isPoseValid: profile.isComplete, phase: phase, action: action, reelSpeed: reelSpeed, castPower: castPower, castHoldDuration: castHoldDuration, debug: debug, castSnapshot: castSnapshot)
    }

    private func snapshot(input: RodMotionInput, orientation: RodOrientation, holdDuration: TimeInterval) -> CastSnapshot {
        CastSnapshot(
            orientation: orientation,
            timestamp: input.timestamp,
            backswingHoldDuration: holdDuration
        )
    }
}
