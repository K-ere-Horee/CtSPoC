//
//  RodDiscovery.swift
//  World
//

import CoreBluetooth
import Foundation
import Shared

/// The Rods found by `TransportHost`'s current scan, and whether that scan has run long enough to
/// act on ones World doesn't know.
@MainActor
final class RodDiscovery {

    private static let settleTime: Duration = .seconds(2)

    private var found: [(rod: NearbyRod, peripheral: CBPeripheral)] = []
    private var hasSettled = false
    private var settleTask: Task<Void, Never>?

    var rods: [NearbyRod] { found.map(\.rod).sorted { $0.name < $1.name } }

    func begin(onSettled: @escaping () -> Void) {
        reset()
        settleTask = Task { [weak self] in
            try? await Task.sleep(for: Self.settleTime)
            guard !Task.isCancelled else { return }
            self?.hasSettled = true
            onSettled()
        }
    }

    func reset() {
        settleTask?.cancel()
        hasSettled = false
        found.removeAll()
    }

    /// CoreBluetooth reports a Rod again once the scan response adds its name, so this replaces.
    func record(_ peripheral: CBPeripheral, name: String) {
        found.removeAll { $0.rod.id == peripheral.identifier }
        found.append((NearbyRod(id: peripheral.identifier, name: name), peripheral))
    }

    func entry(for id: UUID) -> (rod: NearbyRod, peripheral: CBPeripheral)? {
        found.first { $0.rod.id == id }
    }

    func decide(known: NearbyRod?, allowsAutomaticPairing: Bool) -> RodPairingPolicy.Decision {
        RodPairingPolicy.decide(
            known: known,
            nearby: rods,
            hasSettled: hasSettled,
            allowsAutomaticPairing: allowsAutomaticPairing
        )
    }
}
