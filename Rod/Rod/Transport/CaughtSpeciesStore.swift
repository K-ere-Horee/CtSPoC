//
//  CaughtSpeciesStore.swift
//  Rod
//

import Foundation

final class CaughtSpeciesStore {

    private static let storageKey = "rod.caughtSpecies"

    private(set) var caughtSpeciesIDs: Set<String>

    init() {
        caughtSpeciesIDs = Self.load()
    }

    /// Replaces, not merges, so a World reset carries over.
    func replace(with ids: Set<String>) {
        caughtSpeciesIDs = ids
        save()
    }

    private static func load() -> Set<String> {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return [] }
        return (try? JSONDecoder().decode(Set<String>.self, from: data)) ?? []
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(caughtSpeciesIDs) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
