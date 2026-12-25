//
//  FishSpecies.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 18/07/26.
//

import Foundation

public struct FishSpeciesRange: Codable, Sendable, Equatable {
    public let min: Double
    public let max: Double

    public init(min: Double, max: Double) {
        self.min = min
        self.max = max
    }

    public func randomValue() -> Double {
        Double.random(in: min...max)
    }
}

public enum FishTier: String, Codable, Sendable, CaseIterable {
    case small
    case medium
    case big
    case boss
}

public struct FishSpecies: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let weightRange: FishSpeciesRange
    public let lengthRange: FishSpeciesRange
    /// 0 = weak, 1 = extreme.
    public let resistance: Double
    /// `nil` = plain tug-of-war.
    public let fightPattern: FishFightPattern?
    public let value: Int
    public let tier: FishTier
    public let assetName: String
    /// Metres.
    public let authoredLength: Float
    public let catchTarget: Int
    public let catchOrientationFlipped: Bool
    public let scientificName: String
    public let rarity: FishRarity
    public let description: String
    public let previewAssetName: String?
    public let attribution: String?

    public init(
        id: String,
        name: String,
        weightRange: FishSpeciesRange,
        lengthRange: FishSpeciesRange,
        resistance: Double,
        fightPattern: FishFightPattern? = nil,
        value: Int,
        tier: FishTier,
        assetName: String,
        authoredLength: Float,
        catchTarget: Int,
        catchOrientationFlipped: Bool = false,
        scientificName: String = "",
        rarity: FishRarity = .common,
        description: String = "",
        previewAssetName: String? = nil,
        attribution: String? = nil
    ) {
        self.id = id
        self.name = name
        self.weightRange = weightRange
        self.lengthRange = lengthRange
        self.resistance = min(1, max(0, resistance))
        self.fightPattern = fightPattern
        self.value = value
        self.tier = tier
        self.assetName = assetName
        self.authoredLength = authoredLength
        self.catchTarget = catchTarget
        self.catchOrientationFlipped = catchOrientationFlipped
        self.scientificName = scientificName
        self.rarity = rarity
        self.description = description
        self.previewAssetName = previewAssetName
        self.attribution = attribution
    }
}
