//
//  PairedDeviceStore.swift
//  World
//
//  Created by Calzy Akmal Indyramdhani on 20/07/26.
//

import Foundation
import Shared

/// Remembers the Rod World last played with, across app launches, so it reconnects to that one
/// rather than whichever Rod is discovered first — several Rods and Worlds can be in Bluetooth
/// range of each other in the same room. Saved on every successful connection, since the same
/// phone can come back under a new identifier.
final class PairedDeviceStore {

    private static let identifierKey = "world.pairedRodIdentifier"
    private static let nameKey = "world.pairedRodName"

    private(set) var identifier: UUID?
    private(set) var name: String?

    init() {
        if let stored = UserDefaults.standard.string(forKey: Self.identifierKey) {
            identifier = UUID(uuidString: stored)
        }
        name = UserDefaults.standard.string(forKey: Self.nameKey)
    }

    var rod: NearbyRod? {
        identifier.map { NearbyRod(id: $0, name: name ?? "Rod") }
    }

    func save(identifier: UUID, name: String?) {
        // The same Rod found before its advertised name arrived; the name already known still holds.
        let isUnnamed = identifier == self.identifier && !RodName.isUnique(name)
        let name = isUnnamed ? self.name ?? name : name
        self.identifier = identifier
        self.name = name
        UserDefaults.standard.set(identifier.uuidString, forKey: Self.identifierKey)
        if let name {
            UserDefaults.standard.set(name, forKey: Self.nameKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.nameKey)
        }
    }

    func clear() {
        identifier = nil
        name = nil
        UserDefaults.standard.removeObject(forKey: Self.identifierKey)
        UserDefaults.standard.removeObject(forKey: Self.nameKey)
    }
}
