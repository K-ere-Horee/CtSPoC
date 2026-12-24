//
//  RodNumberStore.swift
//  Rod
//

import Foundation
import Shared

/// This phone's Rod number: picked once per install, then advertised over Bluetooth and shown on
/// screen so the player can recognize it on the Mac.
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
