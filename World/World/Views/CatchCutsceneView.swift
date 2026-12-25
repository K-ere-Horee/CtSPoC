//
//  CatchCutsceneView.swift
//  World
//

import SwiftUI

struct CatchCutsceneView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false

    var body: some View {
        GeometryReader { proxy in
            let isCompact = proxy.size.height < 700
            let bar = proxy.size.height * 0.07

            ZStack(alignment: .bottomLeading) {
                VStack(spacing: 0) {
                    Rectangle().fill(.black).frame(height: isShown ? bar : 0)
                    Spacer()
                    Rectangle().fill(.black).frame(height: isShown ? bar : 0)
                }

                ShadowedLabel(
                    text: "CATCH!",
                    font: .fredokaBold(isCompact ? 72 : 112),
                    color: MainMenuView.cream,
                    shadowColor: MainMenuView.ink,
                    shadowOffset: CGSize(width: 0, height: isCompact ? 4 : 6)
                )
                .rotationEffect(.degrees(-4), anchor: .leading)
                .scaleEffect(isShown || reduceMotion ? 1 : 0.5, anchor: .leading)
                .opacity(isShown ? 1 : 0)
                .animation(.spring(response: 0.4, dampingFraction: 0.55), value: isShown)
                .padding(.leading, isCompact ? 44 : 72)
                .padding(.bottom, bar + (isCompact ? 20 : 36))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            withAnimation(.easeOut(duration: 0.25)) { isShown = true }
        }
    }
}

#Preview {
    CatchCutsceneView()
}
