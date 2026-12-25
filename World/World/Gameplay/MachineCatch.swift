//
//  MachineCatch.swift
//  World
//

import AppKit
import Shared

/// Not in `FishCatalog`: Rod's album and the fish log list everything there.
enum MachineCatch {
    static let species = FishSpecies(
        id: "byom_machine",
        name: "Somebody\u{2019}s Machine",
        weightRange: FishSpeciesRange(min: 9.7, max: 9.7),
        lengthRange: FishSpeciesRange(min: 97, max: 97),
        resistance: 0.30,
        value: 97,
        tier: .medium,
        assetName: "prop_machine_01",
        authoredLength: 0.97,
        catchTarget: 1
    )

    static let note = "\u{201C}Bring Your Own Machine,\u{201D} they said. Greetings to everyone at 97KoboLab, Blok M."

    static let odds = 97
}

@MainActor
final class SecretKeys {
    private var monitor: Any?
    private var typed = ""

    init(_ keys: String, action: @escaping @MainActor () -> Void) {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.modifierFlags.isDisjoint(with: [.command, .control, .option]), let key = event.characters else { return event }
            typed = String((typed + key).suffix(keys.count))
            if typed == keys {
                typed = ""
                action()
            }
            // Swallowed, or the Mac beeps.
            return keys.contains(key) ? nil : event
        }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }
}
