//
//  HookPhase.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 15/07/26.
//

import Foundation

public enum HookPhase: String, Codable, Sendable {

    case idle
    case flying
    case hookInWater
    case fishOnHook
    case reeling
    case result
    case practice
}

public extension HookPhase {
    var allowsCasting: Bool { self == .idle }
    var allowsReeling: Bool { self == .hookInWater || isFight }
    var isFight: Bool { self == .fishOnHook || self == .reeling || self == .practice }
}
