//
//  Wildlife.swift
//  World
//

import RealityKit
import simd

/// What an animal can be heard doing.
enum WildlifeCall {
    case quack, peep, flock, splash

    /// Distance in metres up to which the call is at full volume.
    var reach: Float {
        switch self {
        case .quack, .peep: 12
        case .splash: 28
        case .flock: 80
        }
    }
}

/// The animals around the lake: deer on the slopes, a family of ducks, a heron, birds and butterflies.
/// They only add life. Nothing here affects the fishing, and an asset that fails to load is left out.
@MainActor
final class Wildlife {
    private var animals: [any Animal] = []

    /// Called when an animal makes a sound: which one, how far left (-1) or right (1) of the listener
    /// it is, and how near (0...1).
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
        // The drake leads, the hen follows, and the ducklings paddle after her in a row.
        // It's the hen that quacks; a drake is nearly silent.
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

    /// `hook` is where the bobber is while it's out, so the ducks can keep clear of it. `listener` is
    /// the camera.
    func update(deltaTime: Float, hook: SIMD3<Float>?, listener: Entity?, water: WaterEffects) {
        let surroundings = Surroundings(hook: hook, water: water) { [onCall] call, position in
            guard let onCall, let listener else { return }
            let offset = listener.convert(position: position, from: nil)
            let distance = max(simd_length(offset), 0.1)
            onCall(call, 0.8 * offset.x / distance, min(1, call.reach / distance))
        }
        for animal in animals { animal.update(deltaTime: deltaTime, surroundings) }
    }

    /// A fish bursting out of the water: everything that is grazing looks up.
    func startle() {
        for animal in animals { animal.startle() }
    }
}

@MainActor
struct Surroundings {
    let hook: SIMD3<Float>?
    let water: WaterEffects
    /// Makes a sound at a place in the world.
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

/// An animal asset placed in the scene. Its moving parts are separate entities whose origins are the
/// joints, so turning one bends the animal there. The parts are authored Z-up, facing +Y.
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

    /// `heading` turns left from facing away from the dock (-Z); `climb` lifts the nose, `bank` rolls.
    func face(heading: Float, climb: Float = 0, bank: Float = 0) {
        let level = simd_quatf(angle: heading, axis: [0, 1, 0])
        let tilt = simd_quatf(angle: climb, axis: [1, 0, 0]) * simd_quatf(angle: bank, axis: [0, 0, 1])
        place.orientation = level * tilt
    }

    static func heading(along direction: SIMD3<Float>) -> Float { atan2(-direction.x, -direction.z) }

    func part(_ name: String) -> Entity? { asset.findEntity(named: name) }
}

extension Entity {
    /// Bends an animal's part at its joint: `nod` lifts, `turn` looks left, `roll` tips sideways.
    func bend(nod: Float, turn: Float = 0, roll: Float = 0) {
        let look = simd_quatf(angle: turn, axis: [0, 0, 1])
        let tip = simd_quatf(angle: nod, axis: [1, 0, 0]) * simd_quatf(angle: roll, axis: [0, 1, 0])
        orientation = look * tip
    }
}

extension Float {
    /// Moves towards `target`, covering most of the way in about `1 / rate` seconds.
    mutating func ease(to target: Float, rate: Float, deltaTime: Float) {
        self += (target - self) * (1 - exp(-rate * deltaTime))
    }

    /// The same for an angle, going the short way round.
    mutating func easeAngle(to target: Float, rate: Float, deltaTime: Float) {
        let difference = (target - self).remainder(dividingBy: 2 * .pi)
        ease(to: self + difference, rate: rate, deltaTime: deltaTime)
    }
}
