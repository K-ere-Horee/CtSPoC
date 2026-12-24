//
//  CaughtMachine.swift
//  World
//

import RealityKit
import simd

/// The hidden catch (see `MachineCatch`): a home-made audio-visual machine that is still switched on.
/// It hangs by its handle with the screen towards the player, and its cables trail behind.
@MainActor
final class CaughtMachine: Catchable {
    let entity: Entity
    let authoredLength: Float = 0.97

    /// Turns the Z-up model upright; the importer puts it on the entity itself.
    private let upright: simd_quatf
    private let cables: [(entity: Entity, rest: simd_quatf)]
    private var motion = CatchMotion.thrashing
    private var time: Float = 0
    private var speed: Float = 1

    init(entity: Entity) {
        self.entity = entity
        upright = entity.orientation
        cables = ["cable_1", "cable_2", "cable_3", "cable_4", "cable_5", "weed_1", "weed_2", "weed_3"]
            .compactMap { entity.findEntity(named: $0) }
            .map { ($0, $0.orientation) }
        if let screen = entity.findEntity(named: "screen"), let material = try? Self.makeScreen() {
            screen.forEachModel { $0.materials = $0.materials.map { _ in material } }
        }
    }

    func start(_ motion: CatchMotion) {
        self.motion = motion
        time = 0
    }

    func setSpeed(_ speed: Float) { self.speed = speed }

    func stop() { entity.isEnabled = false }

    func hold(mouthAt position: SIMD3<Float>, facing: SIMD3<Float>, back up: SIMD3<Float>, scale: Float, deltaTime: Float) {
        time += deltaTime * speed
        entity.position = position
        entity.scale = SIMD3(repeating: scale)
        let turn: simd_quatf
        let trail: Float
        switch motion {
        case .swimming:
            turn = simd_quatf(angle: 0.32 * sin(time * 0.8), axis: [0, 1, 0])
            // Leaning back, so the screen shines up at the player.
            entity.orientation = turn * simd_quatf(angle: -0.65, axis: [1, 0, 0]) * upright
            trail = 0.95
        case .thrashing:
            // On average towards the camera, which ends up to the left of it.
            turn = simd_quatf(angle: -0.18 + 0.28 * sin(time * 0.8), axis: [0, 1, 0])
            entity.orientation = simd_quatf(from: [0, 1, 0], to: facing) * turn * upright
            trail = 0
        }
        for (index, cable) in cables.enumerated() {
            let phase = Float(index) * 1.7
            let sway = simd_quatf(angle: trail + 0.13 * sin(time * 2.1 + phase), axis: [1, 0, 0])
                * simd_quatf(angle: 0.16 * sin(time * 1.7 + phase * 1.3), axis: [0, 1, 0])
            cable.entity.orientation = sway * cable.rest
        }
    }

    private static func makeScreen() throws -> CustomMaterial {
        var material = try CustomMaterial(
            surfaceShader: .init(named: "machineScreenShader", in: ShaderLibrary.shared()), lightingModel: .lit
        )
        if let overlay = BundledTexture.load("machine_screen", "png", semantic: .raw) {
            material.custom.texture = .init(overlay)
        }
        return material
    }
}
