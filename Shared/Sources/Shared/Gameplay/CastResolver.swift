//
//  CastResolver.swift
//  Shared
//  Created by Calzy Akmal Indyramdhani on 17/07/26.
//

import Foundation

public struct CastVector3: Codable, Sendable, Equatable {
    public let x: Float
    public let y: Float
    public let z: Float

    public init(x: Float, y: Float, z: Float) {
        self.x = x
        self.y = y
        self.z = z
    }

    public static let forward = CastVector3(x: 0, y: 0, z: -1)

    public var length: Float { sqrt((x * x) + (y * y) + (z * z)) }

    public func normalized() -> CastVector3 {
        let magnitude = length
        guard magnitude > 0 else { return .forward }
        return CastVector3(x: x / magnitude, y: y / magnitude, z: z / magnitude)
    }
}

public struct CastSnapshot: Codable, Sendable, Equatable {
    public let orientation: RodOrientation
    public let timestamp: TimeInterval
    public let backswingHoldDuration: TimeInterval

    public init(
        orientation: RodOrientation,
        timestamp: TimeInterval,
        backswingHoldDuration: TimeInterval = 0
    ) {
        self.orientation = orientation
        self.timestamp = timestamp
        self.backswingHoldDuration = backswingHoldDuration
    }
}

public struct CastConfig: Codable, Sendable, Equatable {
    public var minimumLaunchAngle: Float
    public var maximumLaunchAngle: Float
    /// Seconds for the meter to go 0 -> 1 -> 0.
    public var oscillationPeriod: TimeInterval

    public init(
        minimumLaunchAngle: Float = 0.15,
        maximumLaunchAngle: Float = 0.65,
        oscillationPeriod: TimeInterval = 3.5
    ) {
        self.minimumLaunchAngle = minimumLaunchAngle
        self.maximumLaunchAngle = maximumLaunchAngle
        self.oscillationPeriod = oscillationPeriod
    }
}

public struct CastSolution: Codable, Sendable, Equatable {
    public let direction: CastVector3
    public let power: Float
    public let launchAngle: Float
    public let distance: Float

    public init(direction: CastVector3, power: Float, launchAngle: Float, distance: Float = 0) {
        self.direction = direction
        self.power = power
        self.launchAngle = launchAngle
        self.distance = distance
    }

    public func with(distance: Float) -> CastSolution {
        CastSolution(direction: direction, power: power, launchAngle: launchAngle, distance: distance)
    }
}

public struct CastMeterConfig: Codable, Sendable, Equatable {
    public var shortMaximum: Float
    public var mediumMaximum: Float
    public var longMaximum: Float

    public init(shortMaximum: Float = 6, mediumMaximum: Float = 12, longMaximum: Float = 18) {
        self.shortMaximum = shortMaximum
        self.mediumMaximum = mediumMaximum
        self.longMaximum = longMaximum
    }

    public func distance(for power: Float) -> Float {
        let normalized = min(1, max(0, power))
        if normalized < 0.33 { return shortMaximum * (normalized / 0.33) }
        if normalized < 0.66 {
            return shortMaximum + ((mediumMaximum - shortMaximum) * ((normalized - 0.33) / 0.33))
        }
        return mediumMaximum + ((longMaximum - mediumMaximum) * ((normalized - 0.66) / 0.34))
    }
}

public struct CastResolver: Sendable {
    public let config: CastConfig

    public init(config: CastConfig = CastConfig()) {
        self.config = config
    }

    public func resolve(_ snapshot: CastSnapshot) -> CastSolution {
        let heading = Float(snapshot.orientation.heading)
        let horizontal = CastVector3(x: -sin(heading), y: 0, z: -cos(heading))

        let period = max(config.oscillationPeriod, 0.001)
        let phase = snapshot.backswingHoldDuration * 2 * Double.pi / period
        let normalizedPower = Float((1 - cos(phase)) / 2)
        let launchAngle = config.minimumLaunchAngle
            + ((config.maximumLaunchAngle - config.minimumLaunchAngle) * normalizedPower)

        return CastSolution(direction: horizontal, power: normalizedPower, launchAngle: launchAngle)
    }
}
