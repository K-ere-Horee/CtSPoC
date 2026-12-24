//
//  SpeciesProgressView.swift
//  World
//

import Shared
import SwiftUI

/// One row's worth of data for `SpeciesProgressView` — kept separate from `FishSpecies` itself so
/// this view doesn't need to know about `FishFightController`/`FishRecordStore` to get the live
/// catch count.
struct SpeciesProgressEntry: Identifiable {
    let id: String
    let name: String
    let tier: FishTier
    let caught: Int
    let target: Int

    var isComplete: Bool { caught >= target }
}

/// ADR-119: "fish log" of every `FishCatalog.all` species with its catch count and target, all
/// visible from the start so it doubles as a preview of what's still ahead.
///
/// Styled as a quest tracker rather than a checklist (playtest feedback, with Coral Island's
/// objective panel as the reference): species are grouped under the tier that unlocks them, each
/// group led by a ringed icon and a muted heading, on a borderless translucent panel. The dark tint
/// over the blur keeps white text legible above bright water and sky.
struct SpeciesProgressView: View {
    let entries: [SpeciesProgressEntry]

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    private var tiers: [FishTier] {
        FishTier.allCases.filter { tier in entries.contains { $0.tier == tier } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(tiers, id: \.self) { tier in
                if tier != tiers.first {
                    Rectangle()
                        .fill(.white.opacity(0.18))
                        .frame(height: 1)
                }
                SpeciesProgressGroup(tier: tier, entries: entries.filter { $0.tier == tier })
            }
        }
        .padding(16)
        .frame(width: 316, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 14)
                .fill(.ultraThinMaterial)
                .overlay(Self.panelColor.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
                .environment(\.colorScheme, .dark)
        }
    }
}

private struct SpeciesProgressGroup: View {
    let tier: FishTier
    let entries: [SpeciesProgressEntry]

    private static let iconColor = Color(red: 0.98, green: 0.78, blue: 0.56)
    private static let completeColor = Color(red: 0.45, green: 0.85, blue: 0.5)

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Self.iconColor)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(Self.iconColor, lineWidth: 2.5))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.fredoka(15))
                    .foregroundStyle(.white.opacity(0.7))

                ForEach(entries) { row($0) }
            }
        }
    }

    private func row(_ entry: SpeciesProgressEntry) -> some View {
        HStack(spacing: 8) {
            Group {
                if entry.isComplete {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Self.completeColor)
                } else {
                    Circle().fill(.white).frame(width: 5, height: 5)
                }
            }
            .frame(width: 12)

            Text(entry.name)
                .font(.fredokaBold(17))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

            Spacer(minLength: 8)

            HStack(spacing: 0) {
                Text("\(min(entry.caught, entry.target))")
                    .font(.fredokaBold(17))
                    .foregroundStyle(entry.isComplete ? Self.completeColor : .white)
                Text("/\(entry.target)")
                    .font(.fredoka(17))
                    .foregroundStyle(.white.opacity(0.7))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var title: String {
        switch tier {
        case .small: "Small Fish"
        case .medium: "Medium Fish"
        case .big: "Big Fish"
        case .boss: "Legendary Catch"
        }
    }

    private var symbol: String {
        switch tier {
        case .small: "fish"
        case .medium: "fish.fill"
        case .big: "water.waves"
        case .boss: "crown.fill"
        }
    }
}
