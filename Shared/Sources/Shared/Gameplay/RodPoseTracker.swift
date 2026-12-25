//
//  RodPoseTracker.swift
//  Shared
//

import Foundation

/// Ignores roll, so reeling never moves the rod.
struct RodPoseTracker: Sendable {

    private enum Limit {
        static let heldRoll = 40.0.radians
        static let aimingRoll = 25.0.radians
        static let aimingPitch = 80.0.radians
        /// rad/s.
        static let aimingRotationRate = 6.0

        static let flippedRoll = 140.0.radians
        static let overShoulderTwist = 70.0.radians
        static let overShoulderGap: TimeInterval = 0.5
        static let tilt = 170.0.radians

        static let swingWindow: TimeInterval = 0.3
        static let pullBack = 6.0.radians
    }

    private(set) var heading = 0.0
    private(set) var tilt = 0.0
    private var trackedAt = -TimeInterval.infinity
    private var returnedAt = -TimeInterval.infinity
    private var recentTilts: [(timestamp: TimeInterval, tilt: Double)] = []

    var orientation: RodOrientation { .from(pitch: tilt, roll: 0, yaw: heading) }

    var isPullingBack: Bool {
        guard let lowest = recentTilts.map(\.tilt).min(),
              let highest = recentTilts.map(\.tilt).max()
        else { return false }
        let hasSwungForward = highest - tilt >= Limit.pullBack
        return tilt - lowest >= Limit.pullBack && !hasSwungForward && !hasJustReturned
    }

    private var hasJustReturned: Bool { trackedAt - returnedAt < Limit.swingWindow }

    mutating func update(with input: RodMotionInput, idle: MotionPose) {
        recentTilts.removeAll { input.timestamp - $0.timestamp > Limit.swingWindow }

        let roll = abs(MotionPose.wrapped(input.roll - idle.roll))
        if roll < Limit.heldRoll {
            tilt = input.pitch - idle.pitch
            updateHeading(with: input, roll: roll, idle: idle)
        } else if roll > Limit.flippedRoll,
                  input.timestamp - trackedAt < Limit.overShoulderGap,
                  twist(of: input, from: idle) < Limit.overShoulderTwist {
            tilt = min(Limit.tilt, .pi - input.pitch - idle.pitch)
        } else {
            return
        }
        if input.timestamp - trackedAt > Limit.swingWindow { returnedAt = input.timestamp }
        trackedAt = input.timestamp
        recentTilts.append((input.timestamp, tilt))
    }

    private mutating func updateHeading(with input: RodMotionInput, roll: Double, idle: MotionPose) {
        guard roll < Limit.aimingRoll,
              abs(input.pitch) < Limit.aimingPitch,
              input.rotationRateMagnitude < Limit.aimingRotationRate
        else { return }
        let turn = MotionPose.wrapped(input.yaw - idle.yaw)
        heading = MotionPose.wrapped(heading + MotionPose.wrapped(turn - heading) * 0.5)
    }

    private func twist(of input: RodMotionInput, from idle: MotionPose) -> Double {
        // CoreMotion rolls the opposite way to `RodOrientation.from`.
        let start = RodOrientation.from(pitch: idle.pitch, roll: -idle.roll, yaw: idle.yaw)
        let current = RodOrientation.from(pitch: input.pitch, roll: -input.roll, yaw: input.yaw)
        let change = start.inverted() * current
        return abs(MotionPose.wrapped(2 * atan2(change.z, change.w)))
    }
}

public extension RodOrientation {
    /// Radians, positive to the left.
    var heading: Double { 2 * atan2(y, w) }
    /// Radians, negative is forward.
    var tilt: Double { MotionPose.wrapped(2 * atan2(x, w)) }
}

private extension Double {
    var radians: Double { self * .pi / 180 }
}
