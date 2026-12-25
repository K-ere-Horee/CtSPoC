//
//  CastMeterView.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 15/07/26.
//

import Shared
import SwiftUI

struct CastMeterView: View {
    let castSolution: CastSolution?
    let power: Float
    let phase: RodMotionPhase
    let holdDuration: TimeInterval
    let zoneBoundaryPowers: (green: Float, yellow: Float)

    private var isVisible: Bool {
        phase == .backswing || phase == .charging || phase == .forwardSwing
            || phase == .release || phase == .followThrough
    }

    private let reelSize: CGFloat = 45
    private let barHeight: CGFloat = 24
    private static let darkEnd = Color(red: 0.16, green: 0.12, blue: 0.09)

    var body: some View {
        Group {
            if isVisible {
                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { geometry in
                        let trackWidth: CGFloat = geometry.size.width - reelSize * 0.5
                        let clampedPower: CGFloat = CGFloat(min(1, max(0, power)))
                        let fillWidth: CGFloat = clampedPower * trackWidth
                        let markerOffset: CGFloat = reelSize * 0.5 + fillWidth - 9

                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Self.darkEnd)
                                .overlay(Capsule().stroke(.white, lineWidth: 2))
                                .frame(width: trackWidth, height: barHeight)
                                .padding(.leading, reelSize * 0.5)

                            Capsule()
                                .fill(
                                    LinearGradient(
                                        stops: [
                                            .init(color: .green, location: 0),
                                            .init(color: .yellow, location: CGFloat(zoneBoundaryPowers.green)),
                                            .init(color: .yellow, location: CGFloat(zoneBoundaryPowers.yellow)),
                                            .init(color: .red, location: 1)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: trackWidth, height: barHeight)
                                .frame(width: fillWidth, alignment: .leading)
                                .clipped()
                                .padding(.leading, reelSize * 0.5)

                            bundleImage("fish_sign")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 18, height: barHeight + 16)
                                .shadow(color: .black.opacity(0.4), radius: 2)
                                .offset(x: markerOffset)

                            bundleImage("roll")
                                .resizable()
                                .scaledToFit()
                                .frame(width: reelSize, height: reelSize)
                        }
                    }
                    .frame(height: max(barHeight, reelSize))

                    HStack {
                        Text(String(format: "Holding %.1fs", holdDuration))
                        Spacer()
                        if let castSolution, phase == .release || phase == .followThrough {
                            Text(String(format: "Power %.2f \u{2022} Distance %.1f m", castSolution.power, castSolution.distance))
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                }
            }
        }
    }
}
