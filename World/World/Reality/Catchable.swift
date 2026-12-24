//
//  Catchable.swift
//  World
//

import RealityKit
import simd

/// Something that can hang on the line, held where the hook has it.
@MainActor
protocol Catchable: AnyObject {
    var entity: Entity { get }
    /// From where the hook holds it to its far end in the asset's own units, before `scale`.
    var authoredLength: Float { get }

    func start(_ motion: CatchMotion)
    func setSpeed(_ speed: Float)
    func stop()
    /// Puts the held end exactly at `position`, pointing along `facing`, with the back towards `up`.
    func hold(mouthAt position: SIMD3<Float>, facing: SIMD3<Float>, back up: SIMD3<Float>, scale: Float, deltaTime: Float)
}

enum CatchMotion {
    /// Side to side with the back up, for a fish in the water.
    case swimming
    /// The asset's own clip. Some of them roll the body by 40 degrees and curl it up, which
    /// suits a fish on a line but makes one in the water look as if it lay on its side.
    case thrashing
}
