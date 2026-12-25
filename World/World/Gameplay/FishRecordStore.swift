//
//  FishRecordStore.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 18/07/26.
//

import Foundation

final class FishRecordStore {

    private static let storageKey = "world.fishRecords"
    private static let catchCountStorageKey = "world.fishCatchCounts"

    private var bestWeightBySpeciesID: [String: Double]
    private var catchCountBySpeciesID: [String: Int]

    init() {
        bestWeightBySpeciesID = Self.load()
        catchCountBySpeciesID = Self.loadCounts()
    }

    var caughtSpeciesIDs: Set<String> {
        Set(bestWeightBySpeciesID.keys)
    }

    @discardableResult
    func recordCatch(speciesID: String, weight: Double) -> Bool {
        catchCountBySpeciesID[speciesID, default: 0] += 1
        saveCounts()

        if let previousBest = bestWeightBySpeciesID[speciesID], weight <= previousBest {
            return false
        }
        bestWeightBySpeciesID[speciesID] = weight
        save()
        return true
    }

    func catchCount(for speciesID: String) -> Int {
        catchCountBySpeciesID[speciesID] ?? 0
    }

    func bestWeight(for speciesID: String) -> Double? {
        bestWeightBySpeciesID[speciesID]
    }

    /// Keeps the best weights.
    func resetCounts() {
        catchCountBySpeciesID = [:]
        saveCounts()
    }

    private static func load() -> [String: Double] {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [:] }
        return (try? JSONDecoder().decode([String: Double].self, from: data)) ?? [:]
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(bestWeightBySpeciesID) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }

    private static func loadCounts() -> [String: Int] {
        guard let data = UserDefaults.standard.data(forKey: catchCountStorageKey) else { return [:] }
        return (try? JSONDecoder().decode([String: Int].self, from: data)) ?? [:]
    }

    private func saveCounts() {
        guard let data = try? JSONEncoder().encode(catchCountBySpeciesID) else { return }
        UserDefaults.standard.set(data, forKey: Self.catchCountStorageKey)
    }
}
