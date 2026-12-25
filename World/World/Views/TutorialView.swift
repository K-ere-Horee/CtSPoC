//
//  TutorialView.swift
//  World
//

import SwiftUI

struct TutorialStep {
    let illustration: String
}

struct TutorialView: View {
    static let steps: [TutorialStep] = [
        TutorialStep(illustration: "tutorial_1_intro"),
        TutorialStep(illustration: "tutorial_2_start_cast"),
        TutorialStep(illustration: "tutorial_3_cast"),
        TutorialStep(illustration: "tutorial_4_wait"),
        TutorialStep(illustration: "tutorial_5_reel_fight"),
        TutorialStep(illustration: "tutorial_6_end"),
    ]

    let stepIndex: Int

    private static let illustrationWidth: CGFloat = 680

    var body: some View {
        if steps.indices.contains(stepIndex) {
            bundleImage(steps[stepIndex].illustration)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: Self.illustrationWidth)
                .allowsHitTesting(false)
        }
    }

    private var steps: [TutorialStep] { Self.steps }
}

#Preview {
    ZStack {
        Color.blue.ignoresSafeArea()
        TutorialView(stepIndex: 0)
    }
}
