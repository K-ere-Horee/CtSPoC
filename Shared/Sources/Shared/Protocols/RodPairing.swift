//
//  RodPairing.swift
//  Shared
//

import Foundation

public enum RodName {
    /// Bluetooth leaves 10 bytes for the name.
    public static let numbers = 100...999

    public static func displayName(for number: Int) -> String { "Rod \(number)" }

    public static func isUnique(_ name: String?) -> Bool {
        guard let name, name.hasPrefix("Rod "), let number = Int(name.dropFirst(4)) else { return false }
        return numbers.contains(number)
    }
}

public struct NearbyRod: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }

    public func isSameRod(as other: NearbyRod) -> Bool {
        id == other.id || (RodName.isUnique(name) && name == other.name)
    }
}

public enum RodPairingPolicy {
    public enum Decision: Equatable, Sendable {
        case wait
        case connect(NearbyRod)
        case askPlayer
    }

    public static func decide(
        known: NearbyRod?,
        nearby: [NearbyRod],
        hasSettled: Bool,
        allowsAutomaticPairing: Bool
    ) -> Decision {
        // The name can arrive after the Rod itself.
        if let known, let match = nearby.first(where: { $0.isSameRod(as: known) }),
           hasSettled || RodName.isUnique(match.name) {
            return .connect(match)
        }
        guard hasSettled, let first = nearby.first else { return .wait }
        if known == nil, allowsAutomaticPairing, nearby.count == 1 {
            return .connect(first)
        }
        return .askPlayer
    }
}
