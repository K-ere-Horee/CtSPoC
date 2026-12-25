//
//  EnvironmentLayout.swift
//  World
//

import Foundation
import RealityKit
import simd

/// Generated in the asset repo (`atlases.py`).
struct EnvironmentInstance: Decodable {
    let asset: String
    let position: SIMD3<Float>
    let yaw: Float
    let scale: Float
    let stretch: Float?
    /// Radians.
    let lean: Float?

    var transform: simd_float4x4 {
        let turn = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: lean ?? 0, axis: [0, 0, 1])
        return Transform(scale: [scale, scale * (stretch ?? 1), scale], rotation: turn, translation: position).matrix
    }
}

struct WildlifeLayout: Decodable {
    struct Deer: Decodable {
        let asset: String
        let scale: Float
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
