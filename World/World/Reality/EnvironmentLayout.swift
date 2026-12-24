//
//  EnvironmentLayout.swift
//  World
//

import Foundation
import RealityKit
import simd

/// One placed copy of a scenery asset. The list is generated in the asset repo
/// (`FishAssets/Environment/Tools/atlases.py`) from the same height function as the terrain mesh, so
/// every instance sits on the ground and its shadow is already painted there. Edit the generator, not
/// the JSON.
struct EnvironmentInstance: Decodable {
    let asset: String
    let position: SIMD3<Float>
    let yaw: Float
    let scale: Float
    /// Height relative to width. There are only three tree models, so each tree gets its own.
    let stretch: Float?
    /// Tilt in radians: trees lean a little, fence sections follow the slope.
    let lean: Float?

    var transform: simd_float4x4 {
        let turn = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: lean ?? 0, axis: [0, 0, 1])
        return Transform(scale: [scale, scale * (stretch ?? 1), scale], rotation: turn, translation: position).matrix
    }
}

/// Where the animals live, from the same generator: it knows the ground height and which spots can be
/// seen from the dock.
struct WildlifeLayout: Decodable {
    struct Deer: Decodable {
        let asset: String
        let scale: Float
        /// Points on the ground, about 25 cm apart.
        let path: [SIMD3<Float>]
    }

    let deer: [Deer]
    let heron: SIMD3<Float>
}

enum EnvironmentLayout {
    static func load(from bundle: Bundle = .main) -> [EnvironmentInstance] {
        decode([EnvironmentInstance].self, named: "environment_layout", from: bundle) ?? []
    }

    static func loadWildlife(from bundle: Bundle = .main) -> WildlifeLayout? {
        decode(WildlifeLayout.self, named: "wildlife", from: bundle)
    }

    private static func decode<Value: Decodable>(_ type: Value.Type, named name: String, from bundle: Bundle) -> Value? {
        guard
            let url = bundle.url(forResource: name, withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let value = try? JSONDecoder().decode(type, from: data)
        else {
            assertionFailure("\(name).json is missing or malformed")
            return nil
        }
        return value
    }
}
