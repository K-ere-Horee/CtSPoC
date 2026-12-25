//
//  LineTensionView.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 18/07/26.
//

import SwiftUI

struct LineTensionView: View {
    let isFighting: Bool
    let tension: Float

    private let dangerLow: Float = 0.15
    private let dangerHigh: Float = 0.85

    private let reelSize: CGFloat = 45
    private let barHeight: CGFloat = 24

    private var warningLabel: String? {
        if tension < dangerLow { return "LOSING FISH" }
        if tension > dangerHigh { return "SNAPPING" }
        return nil
    }

    var body: some View {
        if isFighting {
            VStack(spacing: 6) {
                GeometryReader { geometry in
                    let trackWidth: CGFloat = geometry.size.width - reelSize * 0.5
                    let clampedTension: CGFloat = CGFloat(min(1, max(0, tension)))
                    let markerOffset: CGFloat = reelSize * 0.5 + clampedTension * trackWidth - 9

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [.red, .yellow, .green, .yellow, .red],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .overlay(Capsule().stroke(.white, lineWidth: 2))
                            .frame(width: trackWidth, height: barHeight)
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

                if let warningLabel {
                    Text(warningLabel)
                        .font(.caption2.bold())
                        .foregroundStyle(.red)
                }
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}
