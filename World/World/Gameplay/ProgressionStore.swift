//
//  ProgressionStore.swift
//  World
//

import Foundation
import Shared

final class ProgressionStore {

    private static let storageKey = "world.progression"
    private static let thresholds: [FishTier: Int] = [
        .small: 3,
        .medium: 5,
        .big: 10,
        .boss: 1
    ]

    private struct Counts: Codable {
        var small = 0
        var medium = 0
        var big = 0
        var boss = 0
    }

    private var counts: Counts

    init() {
        counts = Self.load()
    }

    var level: Int {
        if counts.big >= Self.thresholds[.big]! { return 4 }
        if counts.medium >= Self.thresholds[.medium]! { return 3 }
        if counts.small >= Self.thresholds[.small]! { return 2 }
        return 1
    }

    var unlockedTiers: Set<FishTier> {
        switch level {
        case 1: return [.small]
        case 2: return [.small, .medium]
        case 3: return [.small, .medium, .big]
        default: return [.small, .medium, .big, .boss]
        }
    }

    var progressTowardNextLevel: (caught: Int, needed: Int)? {
        switch level {
        case 1: return (counts.small, Self.thresholds[.small]!)
        case 2: return (counts.medium, Self.thresholds[.medium]!)
        case 3: return (counts.big, Self.thresholds[.big]!)
        default:
            return counts.boss >= Self.thresholds[.boss]!
                ? nil
                : (counts.boss, Self.thresholds[.boss]!)
        }
    }

    @discardableResult
    func recordCatch(tier: FishTier) -> Int {
        switch tier {
        case .small: counts.small += 1
        case .medium: counts.medium += 1
        case .big: counts.big += 1
        case .boss: counts.boss += 1
        }
        save()
        return level
    }

    func reset() {
        counts = Counts()
        save()
    }

    private static func load() -> Counts {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else { return Counts() }
        return (try? JSONDecoder().decode(Counts.self, from: data)) ?? Counts()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(counts) else { return }
        UserDefaults.standard.set(data, forKey: Self.storageKey)
    }
}
