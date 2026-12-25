//
//  RodState.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import Foundation

public struct RodState: Codable, Sendable, Equatable {

    public let timestamp: TimeInterval
    public let distance: Float?
    public let directionX: Float?
    public let directionY: Float?
    public let directionZ: Float?
    public let pitch: Double
    public let roll: Double
    public let yaw: Double
    public let orientation: RodOrientation
    public let action: RodAction
    public let reelSpeed: Float
    public let castSolution: CastSolution?
    public let motionPhase: RodMotionPhase
    public let castPower: Float
    public let castHoldDuration: TimeInterval
    public let isFishing: Bool
    public let isCastingArmed: Bool
    public let calibrationStep: CalibrationStep
    /// True for one state only.
    public let tutorialAdvanceRequested: Bool
    /// True for one state only.
    public let tutorialSkipRequested: Bool

    /// Short keys: a state must fit in one BLE packet.
    enum CodingKeys: String, CodingKey {
        case timestamp = "ts"
        case distance = "d"
        case directionX = "dx"
        case directionY = "dy"
        case directionZ = "dz"
        case pitch = "p"
        case roll = "r"
        case yaw = "y"
        case orientation = "o"
        case action = "a"
        case reelSpeed = "rs"
        case castSolution = "cs"
        case motionPhase = "mp"
        case castPower = "cp"
        case castHoldDuration = "chd"
        case isFishing = "f"
        case isCastingArmed = "ca"
        case calibrationStep = "cal"
        case tutorialAdvanceRequested = "tad"
        case tutorialSkipRequested = "tsk"
    }

    public init(
        timestamp: TimeInterval = Date().timeIntervalSince1970,
        spatial: SpatialState = SpatialState(),
        pitch: Double = 0,
        roll: Double = 0,
        yaw: Double = 0,
        orientation: RodOrientation = .identity,
        action: RodAction = .idle,
        reelSpeed: Float = 0,
        castSolution: CastSolution? = nil,
        motionPhase: RodMotionPhase = .invalid,
        castPower: Float = 0,
        castHoldDuration: TimeInterval = 0,
        isFishing: Bool = false,
        isCastingArmed: Bool = false,
        calibrationStep: CalibrationStep = .notStarted,
        tutorialAdvanceRequested: Bool = false,
        tutorialSkipRequested: Bool = false
    ) {
        self.timestamp = timestamp
        distance = spatial.distance
        directionX = spatial.directionX
        directionY = spatial.directionY
        directionZ = spatial.directionZ
        self.pitch = pitch
        self.roll = roll
        self.yaw = yaw
        self.orientation = orientation
        self.action = action
        self.reelSpeed = reelSpeed
        self.castSolution = castSolution
        self.motionPhase = motionPhase
        self.castPower = castPower
        self.castHoldDuration = castHoldDuration
        self.isFishing = isFishing
        self.isCastingArmed = isCastingArmed
        self.calibrationStep = calibrationStep
        self.tutorialAdvanceRequested = tutorialAdvanceRequested
        self.tutorialSkipRequested = tutorialSkipRequested
    }
}
