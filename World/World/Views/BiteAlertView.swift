//
//  BiteAlertView.swift
//  World
//

import SwiftUI

struct BiteAlertView: View {
    let isActive: Bool
    let progress: Float

    private static let panelColor = Color(red: 0.16, green: 0.12, blue: 0.09)
    private let trackHeight: CGFloat = 10

    var body: some View {
        if isActive {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    bundleImage("fish_sign")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 22, height: 22)

                    Text("FLICK TO HOOK!")
                        .font(.title3.bold())
                        .foregroundStyle(.orange)
                }

                GeometryReader { geometry in
                    let fillWidth: CGFloat = CGFloat(min(1, max(0, progress))) * geometry.size.width

                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.black.opacity(0.4))
                            .overlay(Capsule().stroke(.white, lineWidth: 2))

                        Capsule()
                            .fill(.orange)
                            .frame(width: fillWidth)
                    }
                }
                .frame(height: trackHeight)
            }
            .padding(20)
            .frame(width: 260)
            .background(Self.panelColor, in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).stroke(.white, lineWidth: 2))
            .shadow(radius: 24)
        }
    }
}
