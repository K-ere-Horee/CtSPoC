//
//  MotionCalibrator.swift
//  Shared
//

import Foundation

public struct MotionCalibrator: Sendable {

    private enum Tuning {
        static let leadIn: TimeInterval = 1.5
        static let stillDuration: TimeInterval = 1
        /// rad/s.
        static let stillRotationRate = 0.35

        /// g.
        static let weakestFlick = 0.5
        /// g.
        static let clearFlick = 1.2
        static let quietAcceleration = 0.25
        static let quietDuration: TimeInterval = 0.4
        static let strongerFlickWait: TimeInterval = 1.5

        /// rad/s.
        static let reelRotationRate = 1.2
        static let reelDuration: TimeInterval = 2.5
        static let longestReelPause: TimeInterval = 0.5
    }

    public private(set) var step: CalibrationStep = .notStarted
    public private(set) var profile = MotionProfile()

    private var samples: [RodMotionInput] = []
    private var startedAt: TimeInterval?
    private var strongest: RodMotionInput?
    private var lastActiveAt: TimeInterval = 0

    public init() {}

    public mutating func start() {
        self = MotionCalibrator()
        step = .idle
    }

    /// True when this sample completed the step.
    public mutating func add(_ input: RodMotionInput) -> Bool {
        let previousStep = step
        switch step {
        case .idle: captureIdle(input)
        case .cast: captureCast(input)
        case .reel: captureReel(input)
        case .notStarted, .complete: break
        }
        return step != previousStep
    }

    private mutating func captureIdle(_ input: RodMotionInput) {
        let startedAt = startedAt ?? input.timestamp
        self.startedAt = startedAt
        guard input.timestamp - startedAt >= Tuning.leadIn else { return }
        guard input.rotationRateMagnitude < Tuning.stillRotationRate else {
            samples.removeAll()
            return
        }
        samples.append(input)
        guard duration >= Tuning.stillDuration else { return }

        profile.idlePose = MotionPose.mean(of: samples.map(\.pose))
        advance(to: .cast)
    }

    private mutating func captureCast(_ input: RodMotionInput) {
        samples.append(input)
        let strength = abs(input.accelerationZ)
        if strength >= Tuning.quietAcceleration { lastActiveAt = input.timestamp }
        if strength > abs(strongest?.accelerationZ ?? 0) { strongest = input }

        guard let strongest, abs(strongest.accelerationZ) >= Tuning.weakestFlick else { return }
        let isClear = abs(strongest.accelerationZ) >= Tuning.clearFlick
        let hasSettled = input.timestamp - lastActiveAt >= Tuning.quietDuration
        let hasWaited = input.timestamp - strongest.timestamp >= Tuning.strongerFlickWait
        guard (isClear && hasSettled) || hasWaited else { return }

        profile.castPose = MotionPose.mean(of: samples.suffix(10).map(\.pose))
        profile.castAcceleration = min(Tuning.weakestFlick, abs(strongest.accelerationZ) * 0.2)
        profile.castAccelerationSign = strongest.accelerationZ >= 0 ? 1 : -1
        profile.castDuration = 0.8
        advance(to: .reel)
    }

    private mutating func captureReel(_ input: RodMotionInput) {
        if input.rotationRateMagnitude >= Tuning.reelRotationRate { lastActiveAt = input.timestamp }
        guard input.timestamp - lastActiveAt < Tuning.longestReelPause else {
            samples.removeAll()
            return
        }
        samples.append(input)
        guard duration >= Tuning.reelDuration else { return }

        // A full roll averages to nothing useful, so use the half farthest from idle.
        let idle = profile.idlePose
        let farthestFirst = samples.map(\.pose).sorted { $0.distance(to: idle) > $1.distance(to: idle) }
        profile.reelPose = MotionPose.mean(of: Array(farthestFirst.prefix(samples.count / 2)))

        let rates = samples.map(\.rotationRateMagnitude)
        let averageRate = rates.reduce(0, +) / Double(rates.count)
        profile.reelRotationRate = averageRate * 0.3
        profile.reelFullRotationRate = max(profile.reelRotationRate + 0.3, rates.max() ?? averageRate)
        profile.isComplete = true
        advance(to: .complete)
    }

    private var duration: TimeInterval {
        (samples.last?.timestamp ?? 0) - (samples.first?.timestamp ?? 0)
    }

    private mutating func advance(to next: CalibrationStep) {
        step = next
        samples.removeAll()
        strongest = nil
        lastActiveAt = 0
    }
}

private extension RodMotionInput {
    var pose: MotionPose { MotionPose(pitch: pitch, roll: roll, yaw: yaw) }
}
