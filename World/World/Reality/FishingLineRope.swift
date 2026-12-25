//
//  FishingLineRope.swift
//  World
//

import RealityKit
import AppKit
import simd

@MainActor
final class FishingLineRope {
    /// In world space, not under the rod.
    let root: Entity

    private let segmentCount: Int
    private let segmentRestLength: Float
    private var points: [SIMD3<Float>]
    private var previousPoints: [SIMD3<Float>]
    private var segments: [ModelEntity]
    private var initialized = false

    private let gravity: SIMD3<Float> = [0, -5, 0]
    private let damping: Float = 0.92
    private let iterations = 6

    init(segmentCount: Int = 12, totalRestLength: Float = 2.2) {
        self.segmentCount = segmentCount
        self.segmentRestLength = totalRestLength / Float(segmentCount)
        self.points = Array(repeating: .zero, count: segmentCount + 1)
        self.previousPoints = Array(repeating: .zero, count: segmentCount + 1)

        let root = Entity()
        root.name = "FishingLineRope"

        var segments: [ModelEntity] = []
        segments.reserveCapacity(segmentCount)
        for _ in 0..<segmentCount {
            let box = ModelEntity(
                mesh: .generateBox(size: 1),
                materials: [UnlitMaterial(color: NSColor(white: 0.93, alpha: 1))]
            )
            root.addChild(box)
            segments.append(box)
        }
        self.segments = segments
        self.root = root
    }

    #if DEBUG
    var debugFirstPoint: SIMD3<Float> { points[0] }
    var debugLastPoint: SIMD3<Float> { points[segmentCount] }
    #endif

    /// Hiding re-seeds the rope on the next show.
    func setHidden(_ hidden: Bool) {
        root.isEnabled = !hidden
        if hidden { initialized = false }
    }

    private func seed(tip: SIMD3<Float>, end: SIMD3<Float>) {
        for i in 0...segmentCount {
            let t = Float(i) / Float(segmentCount)
            points[i] = tip + (end - tip) * t
            previousPoints[i] = points[i]
        }
        initialized = true
    }

    /// Wider with distance, or it vanishes across the lake.
    private static func width(atDistance distance: Float) -> Float {
        max(0.0025, distance * 0.0016)
    }

    /// `hook` is `nil` while idle.
    func update(tip: SIMD3<Float>, hook: SIMD3<Float>?, viewer: SIMD3<Float>, deltaTime: Float) {
        let restingEnd = tip + SIMD3<Float>(0, -segmentRestLength * Float(segmentCount), 0)
        if !initialized {
            seed(tip: tip, end: hook ?? restingEnd)
        }

        // Long frames blow up the integrator.
        let dt = min(max(deltaTime, 1 / 240), 1 / 30)
        let gravityStep = gravity * (dt * dt)
        for i in 0...segmentCount {
            let current = points[i]
            let velocity = (current - previousPoints[i]) * damping
            points[i] = current + velocity + gravityStep
            previousPoints[i] = current
        }

        points[0] = tip
        if let hook { points[segmentCount] = hook }

        for _ in 0..<iterations {
            for i in 0..<segmentCount {
                let delta = points[i + 1] - points[i]
                let distance = simd_length(delta)
                guard distance > 1e-5 else { continue }
                let correction = delta * (0.5 * (distance - segmentRestLength) / distance)
                if i != 0 { points[i] += correction }
                if !(i + 1 == segmentCount && hook != nil) { points[i + 1] -= correction }
            }
            points[0] = tip
            if let hook { points[segmentCount] = hook }
        }

        for i in 0..<segmentCount {
            let a = points[i]
            let b = points[i + 1]
            let delta = b - a
            let length = simd_length(delta)
            guard length > 1e-5 else {
                segments[i].isEnabled = false
                continue
            }
            segments[i].isEnabled = true
            let direction = delta / length
            let reference: SIMD3<Float> = abs(direction.y) < 0.99 ? [0, 1, 0] : [1, 0, 0]
            let xAxis = simd_normalize(simd_cross(reference, direction))
            let zAxis = simd_cross(xAxis, direction)
            let center = (a + b) * 0.5
            segments[i].position = center
            segments[i].orientation = simd_quatf(simd_float3x3(columns: (xAxis, direction, zAxis)))
            let width = Self.width(atDistance: simd_distance(center, viewer))
            segments[i].scale = [width, length, width]
        }
    }
}
