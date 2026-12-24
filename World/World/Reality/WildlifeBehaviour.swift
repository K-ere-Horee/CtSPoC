//
//  WildlifeBehaviour.swift
//  World
//

import Foundation
import RealityKit
import simd

/// Grazes, looks up now and then, and strolls to and fro along its path.
@MainActor
final class Deer: Animal {
    private enum Mood { case grazing, watching, walking }

    private let body: AnimalBody
    private let head: Entity?
    private let legs: [(entity: Entity, phase: Float)]
    private let path: [SIMD3<Float>]
    private let length: Float
    private var mood = Mood.grazing
    private var remaining: Float
    private var travelled: Float
    private var direction: Float = 1
    private var heading: Float = 0
    private var stride: Float = 0
    private var gait: Float = 0
    private var nod: Float = -1
    private var turn: Float = 0
    private var glance: Float = 0
    private var time: Float

    init(body: AnimalBody, path: [SIMD3<Float>], startingAt start: Float) {
        self.body = body
        self.path = path
        length = zip(path, path.dropFirst()).map { simd_distance($0, $1) }.reduce(0, +)
        travelled = length * (0.2 + 0.6 * start).truncatingRemainder(dividingBy: 1)
        remaining = 3 + 5 * start
        time = 10 * start
        head = body.part("head")
        // The order a deer puts its feet down when it walks.
        legs = [("leg_hl", 0), ("leg_fl", 0.25), ("leg_hr", 0.5), ("leg_fr", 0.75)].compactMap { name, phase in
            body.part(name).map { ($0, phase) }
        }
        heading = AnimalBody.heading(along: slope)
        // Side-on to the dock, which is how a deer is easiest to recognise.
        if Int(start * 10) % 2 == 1 { heading += .pi; direction = -1 }
    }

    func startle() {
        mood = .watching
        remaining = 5
    }

    func update(deltaTime: Float, _ surroundings: Surroundings) {
        time += deltaTime
        remaining -= deltaTime
        if remaining <= 0 { changeMood() }

        gait.ease(to: mood == .walking ? 1 : 0, rate: 3, deltaTime: deltaTime)
        travelled += direction * 0.75 * gait * deltaTime
        if travelled <= 0 || travelled >= length {
            travelled = min(max(travelled, 0), length)
            direction = travelled <= 0 ? 1 : -1
        }
        if gait > 0.05 { heading.easeAngle(to: AnimalBody.heading(along: slope * direction), rate: 1.6 * gait, deltaTime: deltaTime) }
        body.position = ground
        // Leans into the hill, less while it stands across the slope.
        let ahead = SIMD3<Float>(-sin(heading), 0, -cos(heading))
        body.face(heading: heading, climb: 0.6 * slope.y * simd_dot(slope, ahead))

        stride += deltaTime * 1.05 * gait
        for leg in legs { leg.entity.bend(nod: 0.36 * gait * sin(2 * .pi * (stride + leg.phase))) }

        let chewing = mood == .grazing ? 0.07 * sin(time * 2.1) + 0.04 * sin(time * 5.3) : 0
        let level: Float = switch mood {
        case .grazing: -1.18
        case .watching: 0.06
        case .walking: -0.28
        }
        nod.ease(to: level + chewing, rate: mood == .watching ? 4 : 1.8, deltaTime: deltaTime)
        turn.ease(to: mood == .watching ? glance : 0, rate: 2.5, deltaTime: deltaTime)
        head?.bend(nod: nod + 0.03 * gait * sin(4 * .pi * stride), turn: turn)
    }

    private func changeMood() {
        switch mood {
        case .grazing: (mood, remaining) = Bool.random() ? (.watching, .random(in: 2...4)) : (.walking, .random(in: 2.5...5))
        case .watching, .walking: (mood, remaining) = (.grazing, .random(in: 6...13))
        }
        glance = .random(in: -0.8...0.8)
    }

    /// Index into the path and how far along to the next point.
    private var step: (index: Int, fraction: Float) {
        let position = min(max(travelled / length, 0), 1) * Float(path.count - 1)
        let index = min(Int(position), path.count - 2)
        return (index, position - Float(index))
    }

    private var ground: SIMD3<Float> { simd_mix(path[step.index], path[step.index + 1], SIMD3(repeating: step.fraction)) }
    private var slope: SIMD3<Float> { simd_normalize(path[step.index + 1] - path[step.index]) }
}

/// Swims a lazy loop on the open water left of where the hook usually lands. The family shares one
/// loop; `gap` is how many metres behind the leader this one swims.
@MainActor
final class Duck: Animal {
    private static let centre: SIMD3<Float> = [-6.4, 0, -17.5]
    private static let radius: SIMD2<Float> = [3.6, 2.4]
    private static let shyness: Float = 3.2

    private let body: AnimalBody
    private let head: Entity?
    private let gap: Float
    private var angle: Float
    private var dodge: SIMD3<Float> = .zero
    private var heading: Float = 0
    private var hurry: Float = 0
    private var time: Float
    private var untilWake: Float = 0
    private let call: WildlifeCall?
    private var untilCall: Float

    init(body: AnimalBody, gap: Float, call: WildlifeCall?) {
        self.body = body
        self.gap = gap
        self.call = call
        untilCall = 3 + 2 * gap
        angle = 1.1 - gap / 3
        time = gap * 3
        head = body.part("head")
    }

    func update(deltaTime: Float, _ surroundings: Surroundings) {
        time += deltaTime
        let before = body.position
        angle += deltaTime * (0.11 + 0.10 * hurry)
        let across: Float = Self.radius.x * cos(angle) + 0.5 * sin(angle * 2)
        let along: Float = Self.radius.y * sin(angle) + 0.3 * sin(angle * 3)
        let loop = Self.centre + SIMD3(across, 0, along)

        var away = SIMD3<Float>.zero
        if let hook = surroundings.hook {
            let offset = SIMD3(loop.x - hook.x, 0, loop.z - hook.z)
            let distance = max(simd_length(offset), 0.01)
            if distance < Self.shyness { away = offset / distance * (Self.shyness - distance) }
        }
        hurry.ease(to: away == .zero ? 0 : 1, rate: 2, deltaTime: deltaTime)
        dodge += (away - dodge) * (1 - exp(-1.5 * deltaTime))

        let position = loop + dodge + SIMD3(0, 0.012 * sin(time * 1.7), 0)
        body.position = position
        let travel = SIMD3(position.x - before.x, 0, position.z - before.z)
        if simd_length(travel) > 0.0005 { heading.easeAngle(to: AnimalBody.heading(along: travel), rate: 3, deltaTime: deltaTime) }
        body.face(heading: heading, climb: 0.02 * sin(time * 1.7 + 1), bank: 0.03 * sin(time * 1.3))
        head?.bend(nod: 0.10 * sin(time * 2.4), turn: 0.5 * sin(time * 0.43) * sin(time * 0.31))

        if let call {
            // Scolds a bobber that lands too close, though not over and over.
            if away != .zero, hurry < 0.1 { untilCall = min(untilCall, 0.3) }
            untilCall -= deltaTime
            if untilCall <= 0 {
                untilCall = call == .quack ? .random(in: 14...30) : .random(in: 9...20)
                surroundings.call(call, position)
            }
        }

        untilWake -= deltaTime
        if untilWake <= 0 {
            untilWake = 0.22
            let isAdult = gap < 1.5
            surroundings.water.stir(at: position, radius: isAdult ? 0.16 : 0.09, by: isAdult ? -0.006 : -0.003)
        }
    }
}

/// Stands in the shallows, looks around, and every so often stabs at the water.
@MainActor
final class Heron: Animal {
    private let body: AnimalBody
    private let head: Entity?
    private var time: Float = 0
    private var untilStrike: Float = 9
    private var strike: Float = 0
    private let spot: SIMD3<Float>

    init(body: AnimalBody, position: SIMD3<Float>) {
        self.body = body
        spot = position
        head = body.part("head")
        body.position = position
        // Side-on to the dock.
        body.face(heading: 1.25)
    }

    func update(deltaTime: Float, _ surroundings: Surroundings) {
        time += deltaTime
        untilStrike -= deltaTime
        if untilStrike <= 0 {
            untilStrike = .random(in: 10...22)
            strike = 1
        }
        let before = strike
        strike = max(0, strike - deltaTime / 1.4)
        // The moment the beak goes in.
        if before > 0.7, strike <= 0.7 {
            let target = SIMD3<Float>(spot.x - 0.8, 0, spot.z - 0.3)
            surroundings.water.stir(at: target, radius: 0.12, by: -0.03)
            surroundings.call(.splash, target)
        }
        let stab: Float = strike > 0 ? max(0, sin(.pi * min(1, (1 - strike) * 1.6))) : 0
        let nod: Float = 0.05 * sin(time * 0.8) - 1.5 * stab
        let turn: Float = 0.6 * sin(time * 0.35) * (1 - stab)
        head?.bend(nod: nod, turn: turn)
    }
}

/// One bird of a loose flock that crosses the valley, then is gone for a while.
@MainActor
final class FlockBird: Animal {
    private static let span: Float = 80
    private static let speed: Float = 7.5
    private static let cycle: Float = 34

    private let body: AnimalBody
    private let wings: (left: Entity?, right: Entity?)
    private let place: SIMD3<Float>
    private let rhythm: Float
    private let isLeader: Bool
    private var calledOnCrossing = -1
    /// The first flock is already over the hills when the game opens.
    private var time: Float = 8

    init(body: AnimalBody, index: Int) {
        self.body = body
        wings = (body.part("wing_l"), body.part("wing_r"))
        // A ragged V: the leader in front, the others behind it on alternating sides.
        let row = Float((index + 1) / 2), side: Float = index % 2 == 0 ? 1 : -1
        place = [-2.3 * row - 0.5 * side, 0.35 * row * side, 1.9 * row * side]
        rhythm = 1 + 0.13 * sin(Float(index) * 2.7)
        isLeader = index == 0
    }

    func update(deltaTime: Float, _ surroundings: Surroundings) {
        time += deltaTime
        let crossing = Int(time / Self.cycle), elapsed = time - Float(crossing) * Self.cycle
        let direction: Float = crossing % 2 == 0 ? 1 : -1
        let along = -Self.span + Self.speed * elapsed
        body.isVisible = along < Self.span
        guard body.isVisible else { return }
        let height: Float = 23 + 0.04 * along + place.y + 0.5 * sin(time * 0.6 + place.z)
        body.position = [direction * (along + place.x), height, -78 + place.z]
        // One recording holds the whole flock, so only the leader sets it off.
        if isLeader, along > -30, calledOnCrossing != crossing {
            calledOnCrossing = crossing
            surroundings.call(.flock, body.position)
        }
        body.face(heading: direction > 0 ? -.pi / 2 : .pi / 2, climb: 0.05, bank: 0.08 * sin(time * 0.7))
        // A few beats, then a glide.
        let beating: Float = max(0, min(1, 0.5 + 1.6 * sin(time * 0.9 * rhythm + place.z)))
        let beat: Float = 0.12 + (0.62 * sin(time * 11 * rhythm + place.x) - 0.05) * beating
        wings.left?.bend(nod: 0, roll: beat)
        wings.right?.bend(nod: 0, roll: -beat)
    }
}

/// Flutters around one spot near the dock.
@MainActor
final class Butterfly: Animal {
    private let body: AnimalBody
    private let wings: (left: Entity?, right: Entity?)
    private let haunt: SIMD3<Float>
    private var heading: Float = 0
    private var time: Float

    init(body: AnimalBody, haunt: SIMD3<Float>, phase: Float) {
        self.body = body
        self.haunt = haunt
        time = phase * 5
        wings = (body.part("wing_l"), body.part("wing_r"))
    }

    func update(deltaTime: Float, _ surroundings: Surroundings) {
        time += deltaTime
        let before = body.position
        let x: Float = 0.80 * sin(time * 0.50) + 0.16 * sin(time * 2.3)
        let y: Float = 0.26 * sin(time * 0.71) + 0.07 * sin(time * 3.7)
        let z: Float = 0.70 * cos(time * 0.43) + 0.14 * sin(time * 1.9)
        let position = haunt + SIMD3(x, y, z)
        body.position = position
        heading.easeAngle(to: AnimalBody.heading(along: position - before), rate: 4, deltaTime: deltaTime)
        body.face(heading: heading, climb: 0.35)
        let beat = 0.45 + 0.85 * sin(time * 19)
        wings.left?.bend(nod: 0, roll: beat)
        wings.right?.bend(nod: 0, roll: -beat)
    }
}
