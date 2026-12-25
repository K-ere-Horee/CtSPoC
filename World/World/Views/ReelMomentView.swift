//
//  ReelMomentView.swift
//  World
//

import SwiftUI

struct ReelMomentView: View {
    let strength: Double

    @Environment(\.accessibilityReduceMotion) private var reducesMotion

    private static let lineCount = 110
    /// Low on purpose: hand-drawn look.
    private static let framesPerSecond = 12.0

    var body: some View {
        if strength > 0 {
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .environment(\.colorScheme, .dark)
                    .mask(edgeMask)

                TimelineView(.periodic(from: .now, by: reducesMotion ? 60 : 1 / Self.framesPerSecond)) { timeline in
                    let frame = Int(timeline.date.timeIntervalSinceReferenceDate * Self.framesPerSecond)
                    Canvas { context, size in
                        context.fill(Self.lines(frame: frame, in: size), with: .color(.white.opacity(0.75)))
                    }
                }
            }
            .opacity(strength)
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }

    private var edgeMask: some View {
        EllipticalGradient(
            stops: [.init(color: .clear, location: 0.62), .init(color: .black, location: 1)],
            startRadiusFraction: 0, endRadiusFraction: 0.72
        )
    }

    private static func lines(frame: Int, in size: CGSize) -> Path {
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        // Seeded, so extra redraws don't shuffle the lines.
        var random = SeededGenerator(seed: UInt64(truncatingIfNeeded: frame))
        return Path { path in
            for index in 0..<lineCount {
                let angle = (Double(index) + .random(in: 0...1, using: &random)) / Double(lineCount) * 2 * .pi
                let width = Double.random(in: 0.002...0.011, using: &random)
                let tip = Double.random(in: 0.74...1.02, using: &random)
                func point(_ angle: Double, _ radius: Double) -> CGPoint {
                    CGPoint(x: centre.x + cos(angle) * radius * size.width / 2, y: centre.y + sin(angle) * radius * size.height / 2)
                }
                path.move(to: point(angle, tip))
                path.addLine(to: point(angle - width, 1.6))
                path.addLine(to: point(angle + width, 1.6))
                path.closeSubpath()
            }
        }
    }
}

private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
        value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
        return value ^ (value >> 31)
    }
}
