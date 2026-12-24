//
//  EnvironmentSceneBuilder.swift
//  World
//

import RealityKit
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif
import ImageIO
import simd

#if canImport(UIKit)
private typealias PlatformColor = UIColor
#elseif canImport(AppKit)
private typealias PlatformColor = NSColor
#endif

/// Assembles the stocked lake from the USDZ assets shipped by the asset repo. Core pieces share one
/// authored coordinate frame and sit at identity; everything scattered comes from
/// `environment_layout.json` (see `EnvironmentLayout`).
@MainActor
enum EnvironmentSceneBuilder {

    /// Late-morning sun over the player's left shoulder: the far bank, the catch and the rod are
    /// all lit from the front. Matches the bright `cloud_layers` sky rather than golden hour.
    private static let sunElevationDegrees: Float = 38
    private static let sunAzimuthDegrees: Float = 135
    private static let sunColor = PlatformColor(red: 1.0, green: 0.95, blue: 0.86, alpha: 1.0)
    private static let sunIntensity: Float = 7000
    private static let sunDistance: Float = 200

    private static let coreAssetNames = [
        "water_surface",
        "terrain_horizon_ring",
        "dock_main",
        "sky_dome"
    ]

    /// Wind sway per scattered asset, in metres per metre of height. Anything not listed is a rock or a fence.
    private static let sway: [String: Float] = [
        "tree_01": 0.010, "tree_02": 0.009, "tree_03": 0.014,
        "foliage_shrub_01": 0.030, "foliage_grass_01": 0.085, "foliage_reed_01": 0.050,
        "foliage_meadow_01": 0.10, "foliage_meadow_02": 0.10, "foliage_meadow_03": 0.10,
        "foliage_lilypad_01": 0
    ]

    private static let deckHeight: Float = 0.80

    private struct DockProp {
        let assetName: String
        let position: SIMD3<Float>
        let yawDegrees: Float
    }

    /// Exact authored positions from the asset repo's `preview_scene.blend`.
    private static let dockProps = [
        DockProp(assetName: "prop_bucket_01", position: [1.2, deckHeight, -1.5], yawDegrees: 0),
        DockProp(assetName: "prop_tacklebox_01", position: [-1.0, deckHeight, -1.8], yawDegrees: 0),
        DockProp(assetName: "prop_rope_01", position: [0.0, deckHeight, -2.5], yawDegrees: 28.65)
    ]

    static func build(ripples: TextureResource?, underwater: UnderwaterView? = nil) async -> Entity {
        let root = Entity()
        root.name = "EnvironmentRoot"

        for name in coreAssetNames {
            guard let entity = await load(name) else { continue }
            switch name {
            case "water_surface":
                WaterMaterial.apply(to: entity, ripples: ripples, underwater: underwater?.texture)
                underwater?.surface = entity
            case "terrain_horizon_ring": EnvironmentMaterials.applyGround(to: entity)
            case "sky_dome":
                EnvironmentMaterials.brightenSky(entity)
                root.addChild(drifting(entity))
                continue
            default: break
            }
            root.addChild(entity)
        }

        root.addChild(makeSun())
        await addScatter(to: root)
        await addDockProps(to: root)
        return root
    }

    /// Turns the sky once every 45 minutes, so the clouds move with their shadows on the ground. In
    /// thirds, because a rotation can only be animated the short way round.
    private static func drifting(_ sky: Entity) -> Entity {
        let pivot = Entity()
        pivot.addChild(sky)
        let third = 2 * Float.pi / 3
        let turns = (0..<3).compactMap { index in
            try? AnimationResource.generate(with: FromToByAnimation<Transform>(
                from: Transform(rotation: simd_quatf(angle: third * Float(index), axis: [0, 1, 0])),
                to: Transform(rotation: simd_quatf(angle: third * Float(index + 1), axis: [0, 1, 0])),
                duration: 900, timing: .linear, bindTarget: .transform
            ))
        }
        if let animation = try? AnimationResource.sequence(with: turns) { pivot.playAnimation(animation.repeat()) }
        return pivot
    }

    /// Lights `sceneRoot` and everything under it with the sky. It has to go on the scene root, not
    /// on the environment: the rod, bobber and caught fish are siblings of the environment, and
    /// without this their shaded sides render black.
    static func applySkyLight(to sceneRoot: Entity) async {
        guard let light = await makeImageBasedLight() else { return }
        sceneRoot.addChild(light)
        sceneRoot.components.set(ImageBasedLightReceiverComponent(imageBasedLight: light))
    }

    private static func addScatter(to root: Entity) async {
        let instancesByAsset = Dictionary(grouping: EnvironmentLayout.load(), by: \.asset)
        for (assetName, instances) in instancesByAsset {
            guard let template = await load(assetName) else { continue }
            if let sway = sway[assetName] {
                EnvironmentMaterials.applyFoliage(to: template, sway: sway, kind: kind(of: assetName))
            } else {
                EnvironmentMaterials.applyRock(to: template)
            }
            root.addChild(planted(template, at: instances.map(\.transform)))
        }
    }

    /// Draws every copy of an asset in one go. As separate entities the thousand plants cost more
    /// processor time per frame than everything else in the scene together.
    private static func planted(_ template: Entity, at places: [simd_float4x4]) -> Entity {
        let group = Entity()
        group.name = template.name
        template.forEachModelEntity { model, component in
            // Includes the USD importer's Z-up -> Y-up correction, which sits above the mesh.
            let correction = model.transformMatrix(relativeTo: nil)
            guard
                let data = try? LowLevelInstanceData(instanceCount: places.count),
                let instances = try? MeshInstancesComponent(mesh: component.mesh, instances: data)
            else { return }
            data.withMutableTransforms { transforms in
                for (index, place) in places.enumerated() { transforms[index] = place * correction }
            }
            let copies = Entity()
            copies.components.set(component)
            copies.components.set(instances)
            group.addChild(copies)
        }
        return group
    }

    private static func kind(of assetName: String) -> PlantKind {
        switch assetName {
        case "tree_01", "tree_02": .conifer
        case "tree_03": .broadleaf
        case "foliage_lilypad_01": .floating
        default: .groundCover
        }
    }

    private static func addDockProps(to root: Entity) async {
        for prop in dockProps {
            guard let entity = await load(prop.assetName) else { continue }
            entity.position = prop.position
            entity.orientation = simd_quatf(angle: prop.yawDegrees * .pi / 180, axis: [0, 1, 0])
            root.addChild(entity)
        }
    }

    private static func load(_ name: String) async -> Entity? {
        try? await Entity(named: name)
    }

    /// Image-based light from the same equirectangular sky the dome displays, so ambient tint and
    /// reflections match what the player sees overhead.
    private static func makeImageBasedLight() async -> Entity? {
        guard
            let url = Bundle.main.url(forResource: "sky_ibl", withExtension: "jpg"),
            let source = CGImageSourceCreateWithURL(url as CFURL, nil),
            let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
            let resource = try? await EnvironmentResource(equirectangular: cgImage, withName: "sky_ibl")
        else { return nil }

        let entity = Entity()
        entity.name = "SkyIBL"
        entity.components.set(ImageBasedLightComponent(source: .single(resource), intensityExponent: 1.0))
        return entity
    }

    static func makeSun() -> Entity {
        let light = Entity()
        light.name = "SunLight"
        light.components.set(DirectionalLightComponent(color: sunColor, intensity: sunIntensity))
        // `DirectionalLightComponent` casts no shadow without this component. Only the dock, rod, rocks and
        // fish need it: tree shadows are baked into the ground texture (`atlases.py`).
        light.components.set(
            DirectionalLightComponent.Shadow(shadowProjection: .automatic(maximumDistance: 40), depthBias: 2.5)
        )

        let elevation = sunElevationDegrees * .pi / 180
        let azimuth = sunAzimuthDegrees * .pi / 180
        let sunDirection = SIMD3<Float>(
            cos(elevation) * cos(azimuth),
            sin(elevation),
            cos(elevation) * sin(azimuth)
        )
        light.look(at: .zero, from: sunDirection * sunDistance, relativeTo: nil)
        return light
    }
}
