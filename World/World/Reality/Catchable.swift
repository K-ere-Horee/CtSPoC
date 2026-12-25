//
//  Catchable.swift
//  World
//

import RealityKit
import simd

@MainActor
protocol Catchable: AnyObject {
    var entity: Entity { get }
    var authoredLength: Float { get }

    func start(_ motion: CatchMotion)
    func setSpeed(_ speed: Float)
    func stop()
    func hold(mouthAt position: SIMD3<Float>, facing: SIMD3<Float>, back up: SIMD3<Float>, scale: Float, deltaTime: Float)
}

enum CatchMotion {
    case swimming
    /// Some clips roll the body 40°, so only for a fish hanging on the line.
    case thrashing
}
