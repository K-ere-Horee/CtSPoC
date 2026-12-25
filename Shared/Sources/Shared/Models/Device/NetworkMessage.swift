//
//  NetworkMessage.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import Foundation

public enum NetworkMessage: Codable, Sendable {

    case state(RodState)
    case discoveryToken(Data)
    case fishingEvent(FishingEvent)
    case hookPhase(HookPhase)
    case tutorialState(isActive: Bool, stepIndex: Int, stepCount: Int)
    /// Always the full set, never a delta.
    case caughtSpecies(Set<String>)

    public var requiresReliableDelivery: Bool {
        switch self {
        case .state:
            return false
        case .discoveryToken, .fishingEvent, .hookPhase, .tutorialState, .caughtSpecies:
            return true
        }
    }
}
