//
//  HookedFishScene.swift
//  World
//

import AppKit
import RealityKit
import Shared
import simd

/// The fish on the end of the line: towed below the surface during the fight, rising as it comes in,
/// then lifted out by the line once it's caught.
@MainActor
final class HookedFishScene {
    let water: WaterEffects
    let underwater = UnderwaterView()

    private var fishByID: [String: any Catchable] = [:]
    /// The same fish again, for the scene below the surface: an entity can't be in two scenes.
    private var submergedFishByID: [String: any Catchable] = [:]
    private let leader = ModelEntity(mesh: .generateCylinder(height: 1, radius: 0.004), materials: [UnlitMaterial(color: .white)])
    /// How far the fight started from the dock, and how deep the fish is now.
    private var towStart: Float?
    private var depth: Float?
    private var leaderEnds: (hook: SIMD3<Float>, mouth: SIMD3<Float>)?
    private var fish: (any Catchable)?
    private var motion = CatchMotion.swimming
    private var scale: Float = 1
    private var time: Float = 0
    private var nextSplash: Float = 0
    private var lift: Lift?

    init(water: WaterEffects) {
        self.water = water
    }

    /// Loads every species up front, so the first bite of a species doesn't stall the frame loop. A
    /// species whose asset fails to load is caught as an empty hook.
    func load(into root: Entity) async {
        if let below = underwater?.content {
            below.addChild(EnvironmentSceneBuilder.makeSun())
            await EnvironmentSceneBuilder.applySkyLight(to: below)
            below.addChild(leader)
        }
        for species in FishCatalog.all {
            await load(species, into: root) { CaughtFish(entity: $0) }
        }
        await load(MachineCatch.species, into: root) { CaughtMachine(entity: $0) }
    }

    private func load(_ species: FishSpecies, into root: Entity, make: (Entity) -> (any Catchable)?) async {
        guard let entity = try? await Entity(named: species.assetName) else { return }
        let twin = entity.clone(recursive: true)
        entity.isEnabled = false
        twin.isEnabled = false
        fishByID[species.id] = make(entity)
        submergedFishByID[species.id] = make(twin)
        root.addChild(entity)
        underwater?.content.addChild(twin)
    }

    func hide() {
        fish?.stop()
        fish = nil
        lift = nil
        depth = nil
        towStart = nil
        water.setDripping(from: nil)
    }

    /// Draws the fish below the surface. Call once a frame, after the camera has moved.
    func updateUnderwater(eye: Entity?, deltaTime: Float) {
        if let depth, let eye { stretchLeader(eye: eye.position(relativeTo: nil), depth: depth) }
        underwater?.update(depth: depth, eye: eye, deltaTime: deltaTime)
    }

    private func show(speciesID: String, lengthInCentimetres: Double, _ motion: CatchMotion) {
        guard let next = (motion == .swimming ? submergedFishByID : fishByID)[speciesID], next !== fish || motion != self.motion else { return }
        fish?.stop()
        fish = next
        scale = Float(lengthInCentimetres / 100) / next.authoredLength
        next.entity.isEnabled = true
        next.start(motion)
        self.motion = motion
        time = 0
        nextSplash = 0
    }

    // MARK: - Fight

    /// `struggle` is 0 for a tired fish, 1 for one about to break the line.
    func tow(
        speciesID: String, lengthInCentimetres: Double,
        behind hook: SIMD3<Float>, towards rod: SIMD3<Float>, struggle: Float, deltaTime: Float
    ) {
        show(speciesID: speciesID, lengthInCentimetres: lengthInCentimetres, .swimming)
        guard let fish else { return }
        time += deltaTime
        fish.setSpeed(0.7 + 0.6 * struggle)

        let toRod = SIMD3<Float>(rod.x - hook.x, 0, rod.z - hook.z)
        let distance = simd_length(toRod)
        let pull = toRod / max(distance, 0.001)
        let length = fish.authoredLength * scale
        // Deep and faint at first. Every metre of line brings it closer to the surface.
        let start = max(towStart ?? distance, 4)
        towStart = start
        let remaining = min(1, max(0, (distance - 1.5) / (start - 1.5)))
        let shallow = 0.24 + 0.10 * length
        // A small fish stays higher, or it would be lost in the deep.
        // The machine hangs down from the line instead of trailing behind it, so it needs the room below.
        let deep = fish is CaughtMachine ? 0.5 : min(1.5, 0.75 + 0.36 * length)
        let depth = shallow + (deep - shallow) * remaining + 0.04 * sin(time * 0.9)
        self.depth = depth

        // Runs to one side and then the other, because seen from the dock a fish coming straight in is
        // little more than a head.
        let weave = 0.75 * sin(time * 0.95) + 0.22 * sin(time * 3.1)
        let facing = simd_quatf(angle: weave, axis: [0, 1, 0]).act(pull)
        let mouth = hook - pull * (0.10 + 0.25 * depth) - [0, depth, 0]
        // The line pulls its head up.
        let pitch = 0.16 + 0.05 * sin(time * 2.3)
        fish.hold(mouthAt: mouth, facing: simd_normalize(facing + [0, pitch, 0]), back: [0, 1, 0], scale: scale, deltaTime: deltaTime)
        leaderEnds = (hook, mouth)

        // Only a fish near the surface disturbs it.
        let nearness = 1 - remaining
        let flank = mouth - facing * length * (0.35 + 0.35 * abs(sin(time * 5)))
        water.stir(at: flank, radius: 0.12 + 0.08 * length, by: 0.004 * min(1, 0.2 + length) * sin(time * 9) * (0.4 + struggle) * (0.25 + nearness))
        if time >= nextSplash, nearness > 0.6 {
            water.splash(at: mouth - facing * length * 0.8, strength: min(0.5, 0.05 + 0.15 * length + 0.2 * struggle))
            nextSplash = time + Float.random(in: 0.9...2.0) / (0.7 + struggle)
        }
    }

    /// The line between the bobber and the fish. The water shader looks everything up at the fish's
    /// depth, so the top end goes where the shader will look for whatever is under the bobber.
    private func stretchLeader(eye: SIMD3<Float>, depth: Float) {
        guard let (hook, mouth) = leaderEnds else { return }
        let sight = simd_normalize(hook - eye)
        let bent = simd_refract(sight, [0, 1, 0], 0.75)
        let line = hook + bent * (depth / max(-bent.y, 0.3)) - mouth
        leader.position = mouth + line / 2
        leader.orientation = simd_quatf(from: [0, 1, 0], to: simd_normalize(line))
        leader.scale = [1, simd_length(line), 1]
    }

    /// How far the camera stays back during the fight: closer for a small fish, or it's only a speck.
    var viewingDistance: Float {
        guard let fish else { return 2.7 }
        return min(3.1, 1.15 + 0.80 * fish.authoredLength * scale)
    }

    // MARK: - Catch

    /// The catch, in story time: the fish bursts out, hangs on the line, and the view closes in.
    private struct Lift {
        static let rise: Float = 0.6
        static let hold: Float = 0.9
        /// Together with the slow motion below this makes the whole catch last 5 real seconds.
        static let settle: Float = 0.737
        static let duration = rise + hold + settle

        let origin: SIMD3<Float>
        let bodyLength: Float
        var elapsed: Float = 0
        var swing: Float = 0
        var swingSpeed: Float = 1.5
        var hasLeftWater = false

        /// High enough for the tail to clear the water, and for a small fish to be at eye level.
        var hangingHeight: Float { max(bodyLength + 0.45, 1.9) }

        /// Slow motion while the fish hangs there: twice, easing in and out.
        var speed: Float {
            let start: Float, length: Float
            if elapsed < Self.rise { return 1 }
            // Tired out, for as long as the result is on screen.
            if elapsed >= Self.duration { return 0.45 }
            if elapsed < Self.rise + Self.hold { (start, length) = (Self.rise, Self.hold) } else { (start, length) = (Self.rise + Self.hold, Self.settle) }
            let progress = min((elapsed - start) / length, 1)
            let ramp = min(progress / 0.2, (1 - progress) / 0.2, 1)
            return 1 - 0.7 * ramp * ramp * (3 - 2 * ramp)
        }

        /// Overshoots a little before the line takes the weight.
        var height: Float {
            let t = min(elapsed / Self.rise, 1) - 1
            return hangingHeight * (1 + 2.2 * t * t * t + 1.2 * t * t)
        }
    }

    var isLifting: Bool { lift != nil }

    func beginLift(speciesID: String, lengthInCentimetres: Double, from position: SIMD3<Float>) {
        show(speciesID: speciesID, lengthInCentimetres: lengthInCentimetres, .thrashing)
        depth = nil
        let bodyLength = fish.map { $0.authoredLength * scale } ?? 0.3
        lift = Lift(origin: [position.x, 0, position.z], bodyLength: bodyLength)
        water.splash(at: position, strength: min(1.2, 0.35 + 0.35 * bodyLength))
    }

    /// Returns `false` once the cutscene is over. The fish keeps hanging there until `hide()`, as the
    /// picture behind the result.
    func advanceLift(deltaTime: Float) -> Bool {
        guard var lift else { return false }
        let step = deltaTime * lift.speed
        lift.elapsed += step
        time += step
        // A pendulum on the line, settling as it hangs.
        lift.swingSpeed -= (lift.swing * 6 + lift.swingSpeed * 0.9) * step
        lift.swing += lift.swingSpeed * step
        self.lift = lift

        fish?.setSpeed(lift.speed)
        fish?.hold(mouthAt: mouth, facing: lineDirection, back: back, scale: scale, deltaTime: step)

        let tail = mouth - lineDirection * lift.bodyLength
        water.setDripping(from: tail.y > 0 ? mouth - lineDirection * lift.bodyLength * 0.75 : nil, width: 0.06 + 0.06 * lift.bodyLength)
        if tail.y > 0, !lift.hasLeftWater {
            self.lift?.hasLeftWater = true
            water.splash(at: tail, strength: min(0.9, 0.25 + 0.25 * lift.bodyLength))
        } else if lift.hasLeftWater, Float.random(in: 0...1) < 12 * step {
            let spread = 0.08 + 0.08 * lift.bodyLength
            water.stir(at: tail + [.random(in: -spread...spread), 0, .random(in: -spread...spread)], radius: 0.05, by: -0.025)
        }
        return lift.elapsed < Lift.duration
    }

    /// Where the hook is while the fish is being lifted.
    var mouth: SIMD3<Float> {
        guard let lift else { return .zero }
        return lift.origin + [sin(lift.swing) * 0.5, lift.height, 0]
    }

    /// The bobber shrinks with a small fish, or it would hide its head.
    var hookScale: Float { fish.map { min(1, max(0.5, $0.authoredLength * scale / 0.9)) } ?? 1 }

    /// The line runs up out of view from the hook to here.
    var lineTop: SIMD3<Float> { mouth + lineDirection * 2.6 }

    var lineDirection: SIMD3<Float> {
        guard let lift else { return [0, 1, 0] }
        return [-sin(lift.swing), cos(lift.swing), 0]
    }

    /// Side-on to the camera, turning slowly on the line.
    private var back: SIMD3<Float> {
        let turn = 0.45 * sin(time * 1.1)
        return [-cos(turn), 0, sin(turn)]
    }

    /// Level with the fish and as far back as its length needs, so the far bank is behind it. It
    /// drifts sideways only a little: the dock's posts stand on both sides.
    var camera: (eye: SIMD3<Float>, target: SIMD3<Float>)? {
        guard let lift else { return nil }
        let t = min(lift.elapsed / Lift.duration, 1)
        let eased = t * t * (3 - 2 * t)
        let distance = (lift.bodyLength * 1.3 + 0.75) * (1.25 - 0.25 * eased)
        let target = lift.origin + [0, lift.hangingHeight - lift.bodyLength * 0.42, 0]
        let eye = lift.origin + [min(0.6, distance * 0.3) * (1 - 1.8 * eased), max(target.y * 0.92, 1.35), distance]
        // Slides the fish to the right at the end, to leave room for the result.
        let slide = min(1, max(0, (lift.elapsed - Lift.rise - Lift.hold) / Lift.settle))
        let aside = SIMD3<Float>(-0.24 * distance * slide * slide * (3 - 2 * slide), 0, 0)
        return (eye + aside, target + aside)
    }
}
