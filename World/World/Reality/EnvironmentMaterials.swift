//
//  EnvironmentMaterials.swift
//  World
//

import Foundation
import Metal
import RealityKit

enum ShaderLibrary {
    enum LoadError: Error { case unavailable }

    static func shared() throws -> MTLLibrary {
        guard let library = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary() else {
            throw LoadError.unavailable
        }
        return library
    }
}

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

@MainActor
enum EnvironmentMaterials {

    /// Unlit on purpose: full lighting doubled the frame time.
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

    /// Tone mapping greys the dome's whites otherwise.
    static func brightenSky(_ entity: Entity) {
        entity.forEachModel { model in
            model.materials = model.materials.map { material in
                guard var sky = material as? PhysicallyBasedMaterial else { return material }
                sky.emissiveIntensity = 1.5
                return sky
            }
        }
    }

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
    func forEachModel(_ edit: (inout ModelComponent) -> Void) {
        if var model = components[ModelComponent.self] {
            edit(&model)
            components.set(model)
        }
        for child in children { child.forEachModel(edit) }
    }

    func forEachModelEntity(_ visit: (Entity, ModelComponent) -> Void) {
        if let model = components[ModelComponent.self] { visit(self, model) }
        for child in children { child.forEachModelEntity(visit) }
    }
}
