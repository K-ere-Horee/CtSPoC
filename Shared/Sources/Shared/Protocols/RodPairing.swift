//
//  RodPairing.swift
//  Shared
//

import Foundation

/// The name a Rod advertises and shows on its own screen ("Rod 427"), so a player can match the
/// phone in their hand to the entry on the Mac. It also identifies the Rod across sessions:
/// CoreBluetooth's peripheral identifier is local to each Mac and can change for the same phone.
public enum RodName {
    /// Three digits, to stay within the 10 bytes Bluetooth leaves for a local name next to a
    /// 128-bit service UUID.
    public static let numbers = 100...999

    public static func displayName(for number: Int) -> String { "Rod \(number)" }

    /// `false` for the plain "Rod" older builds advertise, which every phone shares.
    public static func isUnique(_ name: String?) -> Bool {
        guard let name, name.hasPrefix("Rod "), let number = Int(name.dropFirst(4)) else { return false }
        return numbers.contains(number)
    }
}

/// A Rod found by World's Bluetooth scan, or the one it last played with.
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

/// Decides which discovered Rod World connects to. World is the only side that chooses; a free Rod
/// accepts whichever World connects.
public enum RodPairingPolicy {
    public enum Decision: Equatable, Sendable {
        case wait
        case connect(NearbyRod)
        /// Several candidates, or only Rods other than the known one: the player picks.
        case askPlayer
    }

    /// - Parameters:
    ///   - hasSettled: the scan has run long enough for every Rod in the room to show up.
    ///   - allowsAutomaticPairing: `false` after the player asks to change Rod, so World doesn't
    ///     reconnect to the one they just left.
    public static func decide(
        known: NearbyRod?,
        nearby: [NearbyRod],
        hasSettled: Bool,
        allowsAutomaticPairing: Bool
    ) -> Decision {
        // The name can arrive a moment after the Rod itself; it's worth waiting for, because it's
        // what recognizes this Rod next time.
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
