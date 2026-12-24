//
//  ResultView.swift
//  World
//
//  Created by Calzy Akmal Indyramdhani on 19/07/26.
//

import Shared
import SwiftUI

/// Shown when `WorldViewModel.hookPhase == .result`, once the catch cutscene is over. Stays until the
/// player presses "Start Casting" on Rod, which dismisses it and arms the next attempt (ADR-061), or
/// "End Fishing" (ADR-038). Nothing here is a button; the last line says what to press.
///
/// The catch itself is the picture: it keeps hanging on the line on the right (`HookedFishScene.camera`
/// makes room for this column), so there is no scrim and no card over it. The column on the left uses
/// the Main Menu's own treatment: cream Fredoka on a gradient of deeper water.
struct ResultView: View {
    let result: FishCatchResult
    /// Where the player stands with this species. `nil` for a catch that isn't in the fish log.
    let progress: SpeciesProgressEntry?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    private static let cream = MainMenuView.cream
    private static let amber = Color(red: 1, green: 0.80, blue: 0.36)

    var body: some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.height < 700

            VStack(alignment: .leading, spacing: 0) {
                bundleImage("scott_yeah")
                    .resizable()
                    .scaledToFit()
                    .frame(width: isCompact ? 120 : 190)
                    // Optical alignment: the drawing has empty margins of its own.
                    .padding(.leading, isCompact ? -8 : -12)
                    .accessibilityHidden(true)

                Text(result.speciesName)
                    .font(.fredokaBold(isCompact ? 40 : 60))
                    .foregroundStyle(Self.cream)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, isCompact ? 8 : 14)

                if result.stars > 0 {
                    stars(size: isCompact ? 20 : 26)
                        .padding(.top, 6)
                }

                measurements(isCompact: isCompact)
                    .padding(.top, isCompact ? 18 : 28)

                footnote(isCompact: isCompact)
                    .padding(.top, isCompact ? 16 : 24)

                Text("Press \u{201C}Start Casting\u{201D} on your Rod to fish again")
                    .font(.fredokaBold(isCompact ? 17 : 21))
                    .foregroundStyle(Self.cream)
                    .padding(.top, isCompact ? 28 : 48)
            }
            .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
            .frame(width: min(480, proxy.size.width * 0.38), alignment: .leading)
            .padding(.leading, isCompact ? 44 : 72)
            .frame(maxHeight: .infinity)
            .offset(x: isShown || reduceMotion ? 0 : -36)
            .opacity(isShown ? 1 : 0)
        }
        .background(alignment: .leading) { deeperWater }
        .onAppear {
            // Comes in from its own edge while the camera is still sliding the fish the other way.
            withAnimation(.easeOut(duration: 0.4)) { isShown = true }
        }
    }

    private var deeperWater: some View {
        LinearGradient(
            stops: [
                .init(color: MainMenuView.deepWater.opacity(0.92), location: 0),
                .init(color: MainMenuView.deepWater.opacity(0.80), location: 0.30),
                .init(color: MainMenuView.deepWater.opacity(0), location: 0.58),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
        .ignoresSafeArea()
        .opacity(isShown ? 1 : 0)
    }

    private func stars(size: CGFloat) -> some View {
        HStack(spacing: 4) {
            ForEach(1...5, id: \.self) { index in
                Image(systemName: "star.fill")
                    .font(.system(size: size))
                    .foregroundStyle(index <= result.stars ? Self.amber : Self.cream.opacity(0.28))
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(result.stars) of 5 stars")
    }

    private func measurements(isCompact: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: isCompact ? 26 : 38) {
            measurement("Weight", String(format: "%.1f", result.weight), unit: "kg", isCompact: isCompact)
            measurement("Length", String(format: "%.0f", result.length), unit: "cm", isCompact: isCompact)
            measurement("Coins", "+\(result.coins)", unit: nil, isCompact: isCompact)
        }
    }

    private func measurement(_ title: String, _ value: String, unit: String?, isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.fredoka(isCompact ? 14 : 17))
                .foregroundStyle(Self.cream.opacity(0.85))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.fredokaBold(isCompact ? 26 : 36))
                if let unit {
                    Text(unit)
                        .font(.fredoka(isCompact ? 16 : 20))
                }
            }
            .foregroundStyle(Self.cream)
        }
        .accessibilityElement(children: .combine)
    }

    private func tally(_ progress: SpeciesProgressEntry) -> String {
        if progress.target == 1 { return "The only one in the lake" }
        return progress.caught >= progress.target ? "All \(progress.target) caught" : "\(progress.caught) of \(progress.target) caught"
    }

    private func footnote(isCompact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if result.isNewRecord {
                Text("New record: your heaviest one yet")
                    .font(.fredokaBold(isCompact ? 16 : 20))
                    .foregroundStyle(Self.amber)
            }
            if let progress {
                Text(tally(progress))
                    .foregroundStyle(Self.cream)
            } else if result.speciesID == MachineCatch.species.id {
                Text(MachineCatch.note)
                    .foregroundStyle(Self.cream)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .font(.fredoka(isCompact ? 16 : 20))
    }
}

#Preview("Caught") {
    ResultView(
        result: FishCatchResult(
            speciesName: "Skipjack Tuna",
            speciesID: "skipjack_tuna",
            weight: 2.8,
            length: 57,
            outcome: .caught,
            stars: 4,
            coins: 120,
            isNewRecord: true
        ),
        progress: nil
    )
    .background(.teal)
    .frame(width: 1200, height: 780)
}
