//
//  FishLogView.swift
//  World
//

import Shared
import SwiftUI

struct SpeciesProgressEntry: Identifiable {
    let id: String
    let name: String
    let tier: FishTier
    let caught: Int
    let target: Int
    /// Kilograms.
    let bestWeight: Double?
    let isUnlocked: Bool

    var isComplete: Bool { caught >= target }
}

struct FishLogView: View {
    let entries: [SpeciesProgressEntry]
    let level: Int
    let lastCatch: FishCatchResult?

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)

    var body: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 22) {
                Text("Fish Log")
                    .font(.fredokaBold(34))

                HStack(alignment: .top, spacing: 0) {
                    stat("Fish caught", "\(entries.reduce(0) { $0 + $1.caught })")
                    stat("Species", "\(entries.filter { $0.caught > 0 }.count) of \(entries.count)")
                    stat("Level", "\(level)")
                    stat("Heaviest", weight(entries.compactMap(\.bestWeight).max()))
                }

                if let lastCatch {
                    Text(summary(lastCatch))
                        .font(.fredoka(17))
                        .foregroundStyle(.white.opacity(0.8))
                }

                HStack(alignment: .top, spacing: 36) {
                    column([.small, .medium])
                    column([.big, .boss])
                }
            }
            .foregroundStyle(.white)
            .padding(32)
            .frame(width: 860)
            .background(Self.panelColor, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white, lineWidth: 2))
            .padding()
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.fredoka(16))
                .foregroundStyle(.white.opacity(0.7))
            Text(value)
                .font(.fredokaBold(28))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func column(_ tiers: [FishTier]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(tiers, id: \.self) { tier in
                FishLogGroup(tier: tier, entries: entries.filter { $0.tier == tier })
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func weight(_ kilograms: Double?) -> String {
        kilograms.map { String(format: "%.1f kg", $0) } ?? "\u{2013}"
    }

    private func summary(_ result: FishCatchResult) -> String {
        let outcome = switch result.outcome {
        case .caught: "Last catch"
        case .escaped: "Last one got away"
        case .lineBreak: "Last one broke the line"
        }
        return String(format: "%@: %@, %.1f kg, %.0f cm", outcome, result.speciesName, result.weight, result.length)
    }
}

private struct FishLogGroup: View {
    let tier: FishTier
    let entries: [SpeciesProgressEntry]

    private static let iconColor = Color(red: 0.98, green: 0.78, blue: 0.56)
    private static let completeColor = Color(red: 0.45, green: 0.85, blue: 0.5)

    private var isUnlocked: Bool { entries.contains(where: \.isUnlocked) }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: isUnlocked ? symbol : "lock.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Self.iconColor)
                .frame(width: 36, height: 36)
                .overlay(Circle().strokeBorder(Self.iconColor, lineWidth: 2.5))

            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.fredoka(16))
                    .foregroundStyle(.white.opacity(0.7))

                ForEach(entries) { row($0) }
            }
        }
        .opacity(isUnlocked ? 1 : 0.5)
    }

    private func row(_ entry: SpeciesProgressEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.name)
                    .font(.fredokaBold(18))
                    .lineLimit(1)
                if let best = entry.bestWeight {
                    Text(String(format: "Best %.1f kg", best))
                        .font(.fredoka(14))
                        .foregroundStyle(.white.opacity(0.7))
                }
            }

            Spacer(minLength: 8)

            if entry.isComplete {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .heavy))
            }
            Text("\(entry.caught)/\(entry.target)")
                .font(.fredokaBold(18))
                .monospacedDigit()
        }
        .foregroundStyle(entry.isComplete ? Self.completeColor : .white)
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
