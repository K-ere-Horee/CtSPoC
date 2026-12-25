//
//  CalibrationStep.swift
//  Shared
//

import Foundation

public enum CalibrationStep: String, Codable, Sendable, Equatable {
    case notStarted
    case idle
    case cast
    case reel
    case complete

    public var isInProgress: Bool { self == .idle || self == .cast || self == .reel }
}
