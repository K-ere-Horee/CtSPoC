//
//  RodNumberStore.swift
//  Rod
//

import Foundation
import Shared

enum RodNumberStore {
    private static let key = "rod.number"

    static func load() -> Int {
        let stored = UserDefaults.standard.integer(forKey: key)
        if RodName.numbers.contains(stored) { return stored }
        let number = Int.random(in: RodName.numbers)
        UserDefaults.standard.set(number, forKey: key)
        return number
    }
}
