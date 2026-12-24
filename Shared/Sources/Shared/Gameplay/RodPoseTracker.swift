//
//  RodPoseTracker.swift
//  Shared
//

import Foundation

/// Follows where the phone points, as a fishing rod would: how far it has turned (`heading`) and
/// leaned back (`tilt`) from the calibrated idle pose. Rolling the phone to reel isn't pointing it
/// anywhere, so both hold still while that happens.
///
/// A real pull back goes past vertical and over the shoulder. There CoreMotion's angles flip — yaw
/// and roll jump by 180° and pitch counts back down — although the phone moves smoothly, so
/// `tilt` carries on past 90° instead.
struct RodPoseTracker: Sendable {

    private enum Limit {
        static let heldRoll = 40.0.radians
        /// Heading is only read from a steady, clearly pointing phone; near vertical it is noise.
        static let aimingRoll = 25.0.radians
        static let aimingPitch = 80.0.radians
        /// rad/s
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

    /// Whether the phone is on its way back rather than being flicked: a quick pull back starts
    /// with the same jolt a flick ends with, so acceleration alone can't tell them apart. A flick
    /// that barely tilts the phone, or returns from a pose that couldn't be followed, isn't one.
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
        // Halfway per sample, so letting go of a held heading eases back instead of jumping.
        let turn = MotionPose.wrapped(input.yaw - idle.yaw)
        heading = MotionPose.wrapped(heading + MotionPose.wrapped(turn - heading) * 0.5)
    }

    /// How far the phone is rolled around its own long axis: near zero when it was only pulled
    /// back, however far.
    private func twist(of input: RodMotionInput, from idle: MotionPose) -> Double {
        // CoreMotion rolls the other way around than `RodOrientation.from`.
        let start = RodOrientation.from(pitch: idle.pitch, roll: -idle.roll, yaw: idle.yaw)
        let current = RodOrientation.from(pitch: input.pitch, roll: -input.roll, yaw: input.yaw)
        let change = start.inverted() * current
        return abs(MotionPose.wrapped(2 * atan2(change.z, change.w)))
    }
}

public extension RodOrientation {
    /// Turn around the vertical axis in radians; positive is left. Together with `tilt`, exact for
    /// the turn-and-tilt orientations `RodState` carries, including tilts past 90°.
    var heading: Double { 2 * atan2(y, w) }
    /// Lean back from the idle pose in radians; negative is forward.
    var tilt: Double { MotionPose.wrapped(2 * atan2(x, w)) }
}

private extension Double {
    var radians: Double { self * .pi / 180 }
}
