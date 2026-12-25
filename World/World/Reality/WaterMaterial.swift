//
//  WaterMaterial.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 17/07/26.
//

import RealityKit
import Metal

@MainActor
enum WaterMaterial {

    static func apply(to entity: Entity, ripples: TextureResource?, underwater: TextureResource?) {
        guard let material = try? makeMaterial(ripples: ripples, underwater: underwater) else { return }
        entity.forEachModel { model in
            model.materials = model.materials.map { _ in material }
        }
    }

    private static func makeMaterial(ripples: TextureResource?, underwater: TextureResource?) throws -> CustomMaterial {
        let library = try ShaderLibrary.shared()
        var material = try CustomMaterial(
            surfaceShader: .init(named: "waterSurfaceShader", in: library),
            geometryModifier: .init(named: "waterGeometryModifier", in: library),
            lightingModel: .lit
        )
        // The slots are only carriers; `WaterShader.metal` reads them.
        if let reflection = BundledTexture.load("lake_reflection", "jpg", semantic: .color) {
            material.baseColor.texture = .init(reflection)
        }
        // MIT licensed (three.js).
        if let normals = BundledTexture.load("water_normal", "jpg", semantic: .normal) {
            material.normal.texture = .init(normals)
        }
        if let lakeMap = BundledTexture.load("lake_map", "png", semantic: .raw) {
            material.custom.texture = .init(lakeMap)
        }
        if let ripples { material.emissiveColor.texture = .init(ripples) }
        if let underwater { material.specular.texture = .init(underwater) }
        return material
    }
}
