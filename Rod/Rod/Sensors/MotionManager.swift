//
//  MotionManager.swift
//  Rod
//
//  Created by Calzy Akmal Indyramdhani on 17/07/26.
//

import CoreMotion

@MainActor
final class MotionManager {

    private let manager = CMMotionManager()

    var onUpdate: ((MotionSample) -> Void)?

    var isAvailable: Bool {
        manager.isDeviceMotionAvailable
    }

    func start() {
        guard manager.isDeviceMotionAvailable else { return }

        // A flick swings the phone 150° in about 0.15 s. An iPhone 17 delivered a sample every 60 ms
        // when asked for 30 Hz, too few to describe it, and every 30 ms when asked for 60 Hz.
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let motion else { return }
            self?.onUpdate?(MotionSample(
                timestamp: motion.timestamp,
                pitch: motion.attitude.pitch,
                roll: motion.attitude.roll,
                yaw: motion.attitude.yaw,
                accelerationZ: motion.userAcceleration.z,
                rotationRateMagnitude: sqrt(
                    pow(motion.rotationRate.x, 2) +
                    pow(motion.rotationRate.y, 2) +
                    pow(motion.rotationRate.z, 2)
                )
            ))
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }
}

struct MotionSample {
    let timestamp: TimeInterval
    let pitch: Double
    let roll: Double
    let yaw: Double
    let accelerationZ: Double
    let rotationRateMagnitude: Double
}
