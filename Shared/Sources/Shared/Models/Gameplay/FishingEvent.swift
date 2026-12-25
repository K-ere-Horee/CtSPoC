//
//  FishingEvent.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 15/07/26.
//

import Foundation

public enum FishingEvent: String, Codable, Sendable, Equatable {
    case cast
    case hookSplash
    case reelTick
    case fishInterested
    case fishBite
    case fishEscaped
    case catchFish
    case lineBreak
    case reelTensionLow
    case reelTensionMedium
    case reelTensionHigh
    /// Rod -> World.
    case fightFlick
    case biteAlert
    /// Rod -> World.
    case hookSet
    case fishGaveUp
    case reelMoment
    /// Rod -> World. Not in `RodState`: states may be dropped.
    case practiceRequested
    /// Rod -> World.
    case practiceFinished
    /// Rod -> World.
    case fishLogOpened
    /// Rod -> World.
    case fishLogClosed
}
