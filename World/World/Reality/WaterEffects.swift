//
//  WaterEffects.swift
//  World
//

import AppKit
import RealityKit
import simd

/// Splashes, drips and ripples. Callers say what touched the water; this decides how it looks.
@MainActor
final class WaterEffects {
    let root = Entity()
    let ripples = WaterRipples()

    /// Reused in turn, so a second splash doesn't cut the first one short.
    private let splashes: [Entity]
    private var nextSplash = 0
    private let drips = Entity()
    private var untilRise: Float = 2

    init() {
        root.name = "WaterEffects"
        splashes = (0..<4).map { _ in Entity() }
        splashes.forEach { root.addChild($0) }
        drips.components.set(Self.dripEmitter())
        root.addChild(drips)
        root.addChild(Self.makePollen())
    }

    func update(deltaTime: Float) {
        untilRise -= deltaTime
        if untilRise <= 0 {
            untilRise = .random(in: 2...6)
            // A fish somewhere out there taking an insect: nothing but rings.
            ripples?.push(at: [.random(in: -11...11), 0, .random(in: -28 ... -9)], radius: 0.10, by: .random(in: -0.045 ... -0.02))
        }
        ripples?.update(deltaTime: deltaTime)
    }

    /// `strength` 0.3 is a bobber landing, 1 a large fish breaking the surface.
    func splash(at position: SIMD3<Float>, strength: Float) {
        let entity = splashes[nextSplash]
        nextSplash = (nextSplash + 1) % splashes.count
        entity.position = [position.x, 0.02, position.z]
        var emitter = Self.splashEmitter(strength: strength)
        emitter.burst()
        entity.components.set(emitter)
        ripples?.push(at: position, radius: 0.10 + 0.14 * strength, by: -0.03 - 0.05 * strength, foam: min(1, 0.6 + strength))
    }

    /// Something moving through the surface: a bobbing float, a fish's flank.
    func stir(at position: SIMD3<Float>, radius: Float, by push: Float, foam: Float = 0) {
        ripples?.push(at: position, radius: radius, by: push, foam: foam)
    }

    func setDripping(from position: SIMD3<Float>?, width: Float = 0.1) {
        guard var emitter = drips.components[ParticleEmitterComponent.self] else { return }
        emitter.isEmitting = position != nil
        emitter.emitterShapeSize = [width, width * 2, width]
        drips.components.set(emitter)
        if let position { drips.position = position }
    }

    private static func splashEmitter(strength: Float) -> ParticleEmitterComponent {
        var emitter = dropletEmitter()
        emitter.emitterShape = .cylinder
        emitter.emitterShapeSize = SIMD3(0.10 + 0.35 * strength, 0.02, 0.10 + 0.35 * strength)
        emitter.speed = 1.4 + 2.4 * strength
        emitter.speedVariation = 1.0 + 1.9 * strength
        emitter.burstCount = Int(300 + 2600 * strength)
        emitter.burstCountVariation = 60
        emitter.mainEmitter.birthRate = 0
        emitter.mainEmitter.spreadingAngle = 0.55
        emitter.mainEmitter.size = 0.006 + 0.005 * strength
        emitter.mainEmitter.lifeSpan = 0.55 + 0.35 * Double(strength)
        return emitter
    }

    private static func dripEmitter() -> ParticleEmitterComponent {
        var emitter = dropletEmitter()
        emitter.emitterShape = .box
        emitter.speed = 0.05
        emitter.isEmitting = false
        emitter.mainEmitter.birthRate = 90
        emitter.mainEmitter.size = 0.010
        emitter.mainEmitter.lifeSpan = 0.7
        return emitter
    }

    /// Specks drifting in the sun over the water.
    private static func makePollen() -> Entity {
        var emitter = ParticleEmitterComponent()
        emitter.emitterShape = .box
        emitter.emitterShapeSize = [16, 3, 14]
        emitter.birthLocation = .volume
        emitter.speed = 0.06
        emitter.mainEmitter.birthRate = 14
        emitter.mainEmitter.lifeSpan = 9
        emitter.mainEmitter.size = 0.006
        emitter.mainEmitter.sizeVariation = 0.004
        emitter.mainEmitter.noiseStrength = 0.12
        emitter.mainEmitter.noiseScale = 0.6
        emitter.mainEmitter.acceleration = [0.02, 0.004, 0]
        emitter.mainEmitter.isLightingEnabled = false
        emitter.mainEmitter.opacityCurve = .gradualFadeInOut
        emitter.mainEmitter.color = .constant(.single(NSColor(red: 1, green: 0.97, blue: 0.82, alpha: 0.75)))
        let entity = Entity()
        entity.position = [0, 2.1, -10]
        entity.components.set(emitter)
        return entity
    }

    private static func dropletEmitter() -> ParticleEmitterComponent {
        var emitter = ParticleEmitterComponent()
        emitter.birthLocation = .volume
        emitter.birthDirection = .world
        emitter.emissionDirection = [0, 1, 0]
        emitter.fieldSimulationSpace = .global
        emitter.particlesInheritTransform = false
        emitter.mainEmitter.acceleration = [0, -9.8, 0]
        emitter.mainEmitter.sizeVariation = 0.006
        emitter.mainEmitter.lifeSpanVariation = 0.2
        emitter.mainEmitter.stretchFactor = 3
        emitter.mainEmitter.blendMode = .alpha
        emitter.mainEmitter.isLightingEnabled = false
        emitter.mainEmitter.opacityCurve = .linearFadeOut
        emitter.mainEmitter.color = .constant(.single(NSColor(red: 0.90, green: 0.96, blue: 1.0, alpha: 0.9)))
        return emitter
    }
}
