//
//  FishCatchResult.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 18/07/26.
//

struct FishCatchResult: Equatable {
    enum Outcome: String {
        case caught = "Caught"
        case escaped = "Escaped"
        case lineBreak = "Line Broke"
    }

    let speciesName: String
    let speciesID: String
    let weight: Double
    let length: Double
    let outcome: Outcome
    let stars: Int
    let coins: Int
    let isNewRecord: Bool
}
