//
//  EnvironmentMaterials.swift
//  World
//

import Foundation
import Metal
import RealityKit

/// The app's compiled Metal library, shared by every custom material in the scene.
enum ShaderLibrary {
    enum LoadError: Error { case unavailable }

    static func shared() throws -> MTLLibrary {
        guard let library = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary() else {
            throw LoadError.unavailable
        }
        return library
    }
}

/// What the foliage shader needs to know about a plant. Only trees have an inside that is in shade.
enum PlantKind {
    case groundCover, conifer, broadleaf, floating

    var isTree: Bool { self == .conifer || self == .broadleaf }
}

@MainActor
enum BundledTexture {
    static func load(_ name: String, _ ext: String, semantic: TextureResource.Semantic) -> TextureResource? {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return nil }
        return try? TextureResource.load(contentsOf: url, withName: name, options: .init(semantic: semantic))
    }
}

/// Swaps the imported PBR materials of plants, rocks and terrain for the shaders in
/// `EnvironmentShader.metal`, keeping each asset's own base-colour texture.
@MainActor
enum EnvironmentMaterials {

    /// `sway` is in metres per metre of height. Unlit on purpose: the shader does its own cheap sun and
    /// sky, because full lighting on overlapping leaf cards doubled the frame time.
    static func applyFoliage(to entity: Entity, sway: Float, kind: PlantKind) {
        replace(in: entity) { source, library in
            var material = try CustomMaterial(
                surfaceShader: .init(named: "foliageSurfaceShader", in: library),
                geometryModifier: .init(named: "foliageGeometryModifier", in: library),
                lightingModel: .unlit
            )
            material.baseColor.texture = source.baseColor.texture.map { .init($0.resource) }
            material.custom.value = [sway, kind.isTree ? 1 : 0, kind == .broadleaf ? 1 : 0, kind == .floating ? 1 : 0]
            material.faceCulling = .none
            return material
        }
    }

    static func applyRock(to entity: Entity) {
        replace(in: entity) { source, library in
            try CustomMaterial(from: source, surfaceShader: .init(named: "rockSurfaceShader", in: library))
        }
    }

    static func applyGround(to entity: Entity) {
        let detail = BundledTexture.load("ground_detail", "jpg", semantic: .raw)
        replace(in: entity) { source, library in
            var material = try CustomMaterial(
                from: source,
                surfaceShader: .init(named: "groundSurfaceShader", in: library)
            )
            if let detail { material.custom.texture = .init(detail) }
            return material
        }
    }

    /// The dome is emissive, and tone mapping pulls its whites down to grey at the default intensity.
    static func brightenSky(_ entity: Entity) {
        entity.forEachModel { model in
            model.materials = model.materials.map { material in
                guard var sky = material as? PhysicallyBasedMaterial else { return material }
                sky.emissiveIntensity = 1.5
                return sky
            }
        }
    }

    /// A material that cannot be converted is left as imported, so a shader problem degrades the
    /// look instead of removing the object.
    private static func replace(
        in entity: Entity,
        with convert: (PhysicallyBasedMaterial, MTLLibrary) throws -> CustomMaterial
    ) {
        guard let library = try? ShaderLibrary.shared() else { return }
        entity.forEachModel { model in
            model.materials = model.materials.map { material in
                guard let source = material as? PhysicallyBasedMaterial else { return material }
                return (try? convert(source, library)) ?? material
            }
        }
    }
}

extension Entity {
    /// Visits every mesh below this entity; edits to the component are written back.
    func forEachModel(_ edit: (inout ModelComponent) -> Void) {
        if var model = components[ModelComponent.self] {
            edit(&model)
            components.set(model)
        }
        for child in children { child.forEachModel(edit) }
    }

    /// Visits every entity that has a mesh, without changing it.
    func forEachModelEntity(_ visit: (Entity, ModelComponent) -> Void) {
        if let model = components[ModelComponent.self] { visit(self, model) }
        for child in children { child.forEachModelEntity(visit) }
    }
}
