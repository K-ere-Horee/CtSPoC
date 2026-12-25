//
//  Wildlife.swift
//  World
//

import RealityKit
import simd

enum WildlifeCall {
    case quack, peep, flock, splash

    var reach: Float {
        switch self {
        case .quack, .peep: 12
        case .splash: 28
        case .flock: 80
        }
    }
}

@MainActor
final class Wildlife {
    private var animals: [any Animal] = []

    var onCall: ((WildlifeCall, _ pan: Float, _ nearness: Float) -> Void)?

    func load(into root: Entity) async {
        if let layout = EnvironmentLayout.loadWildlife() {
            for (index, deer) in layout.deer.enumerated() {
                guard let body = await AnimalBody(asset: deer.asset, scale: deer.scale, in: root) else { continue }
                animals.append(Deer(body: body, path: deer.path, startingAt: Float(index) * 0.27))
            }
            if let body = await AnimalBody(asset: "animal_heron_01", scale: 1.25, in: root) {
                animals.append(Heron(body: body, position: layout.heron))
            }
        }
        let family: [(asset: String, scale: Float, gap: Float, call: WildlifeCall?)] = [
            ("animal_duck_01", 1.15, 0, nil), ("animal_duck_02", 1.10, 1.0, .quack),
            ("animal_duckling_01", 1.15, 1.75, .peep), ("animal_duckling_01", 1.05, 2.15, nil),
            ("animal_duckling_01", 1.10, 2.60, .peep), ("animal_duckling_01", 1.00, 3.05, nil)
        ]
        for member in family {
            guard let body = await AnimalBody(asset: member.asset, scale: member.scale, in: root) else { continue }
            animals.append(Duck(body: body, gap: member.gap, call: member.call))
        }
        for index in 0..<7 {
            guard let body = await AnimalBody(asset: "animal_bird_01", scale: 1.9, in: root) else { break }
            animals.append(FlockBird(body: body, index: index))
        }
        let haunts: [SIMD3<Float>] = [[-2.5, 1.35, -5.6], [2.9, 1.25, -6.4], [-4.0, 0.9, -8.6]]
        for (index, haunt) in haunts.enumerated() {
            let asset = index == 1 ? "animal_butterfly_02" : "animal_butterfly_01"
            guard let body = await AnimalBody(asset: asset, scale: 1.2, in: root) else { break }
            animals.append(Butterfly(body: body, haunt: haunt, phase: Float(index) * 2.1))
        }
    }

    func update(deltaTime: Float, hook: SIMD3<Float>?, listener: Entity?, water: WaterEffects) {
        let surroundings = Surroundings(hook: hook, water: water) { [onCall] call, position in
            guard let onCall, let listener else { return }
            let offset = listener.convert(position: position, from: nil)
            let distance = max(simd_length(offset), 0.1)
            onCall(call, 0.8 * offset.x / distance, min(1, call.reach / distance))
        }
        for animal in animals { animal.update(deltaTime: deltaTime, surroundings) }
    }

    func startle() {
        for animal in animals { animal.startle() }
    }
}

@MainActor
struct Surroundings {
    let hook: SIMD3<Float>?
    let water: WaterEffects
    let call: (WildlifeCall, SIMD3<Float>) -> Void
}

@MainActor
protocol Animal: AnyObject {
    func update(deltaTime: Float, _ surroundings: Surroundings)
    func startle()
}

extension Animal {
    func startle() {}
}

/// Parts are Z-up, facing +Y, with origins at the joints.
@MainActor
struct AnimalBody {
    private let place = Entity()
    private let asset: Entity

    init?(asset name: String, scale: Float, in root: Entity) async {
        guard let asset = try? await Entity(named: name) else { return nil }
        EnvironmentMaterials.applyRock(to: asset)
        self.asset = asset
        place.name = name
        place.scale = SIMD3(repeating: scale)
        place.addChild(asset)
        root.addChild(place)
    }

    var position: SIMD3<Float> {
        get { place.position }
        nonmutating set { place.position = newValue }
    }

    var isVisible: Bool {
        get { place.isEnabled }
        nonmutating set { place.isEnabled = newValue }
    }

    /// `heading` 0 faces away from the dock.
    func face(heading: Float, climb: Float = 0, bank: Float = 0) {
        let level = simd_quatf(angle: heading, axis: [0, 1, 0])
        let tilt = simd_quatf(angle: climb, axis: [1, 0, 0]) * simd_quatf(angle: bank, axis: [0, 0, 1])
        place.orientation = level * tilt
    }

    static func heading(along direction: SIMD3<Float>) -> Float { atan2(-direction.x, -direction.z) }

    func part(_ name: String) -> Entity? { asset.findEntity(named: name) }
}

extension Entity {
    func bend(nod: Float, turn: Float = 0, roll: Float = 0) {
        let look = simd_quatf(angle: turn, axis: [0, 0, 1])
        let tip = simd_quatf(angle: nod, axis: [1, 0, 0]) * simd_quatf(angle: roll, axis: [0, 1, 0])
        orientation = look * tip
    }
}

extension Float {
    mutating func ease(to target: Float, rate: Float, deltaTime: Float) {
        self += (target - self) * (1 - exp(-rate * deltaTime))
    }

    mutating func easeAngle(to target: Float, rate: Float, deltaTime: Float) {
        let difference = (target - self).remainder(dividingBy: 2 * .pi)
        ease(to: self + difference, rate: rate, deltaTime: deltaTime)
    }
}
