//
//  CalibrationStep.swift
//  Shared
//

import Foundation

/// The motion-calibration sequence a player walks through before their first cast: hold still,
/// flick, reel, then done. Owned by Rod (`MotionCalibrator` advances it) but transmitted via
/// `RodState` (ADR-064) so World can render live calibration guidance — per
/// `GAMEPLAY_ARCHITECTURE_V1.md`, "Calibration instructions appear entirely in World."
public enum CalibrationStep: String, Codable, Sendable, Equatable {
    case notStarted
    case idle
    case cast
    case reel
    case complete

    public var isInProgress: Bool { self == .idle || self == .cast || self == .reel }
}
