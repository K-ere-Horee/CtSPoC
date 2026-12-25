//
//  PairedDeviceStore.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 20/07/26.
//

import Foundation
import Shared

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
