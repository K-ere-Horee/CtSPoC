//
//  FishLane.swift
//  World
//

import simd

/// An arc around the rod, so swerving never changes the line length.
struct FishLane {
    private static let halfWidth: Float = 35 * .pi / 180
    private static let maxCentre: Float = 30 * .pi / 180

    private let rod: SIMD3<Float>
    private let centre: Float

    init(rod: SIMD3<Float>, hook: SIMD3<Float>) {
        self.rod = rod
        centre = min(Self.maxCentre, max(-Self.maxCentre, Self.angle(of: hook, from: rod)))
    }

    /// -1 past the left edge, 1 past the right, 0 inside.
    func edge(at hook: SIMD3<Float>) -> Float {
        let offset = Self.angle(of: hook, from: rod) - centre
        guard abs(offset) > Self.halfWidth else { return 0 }
        return offset < 0 ? -1 : 1
    }

    func move(_ hook: SIMD3<Float>, sideways distance: Float) -> SIMD3<Float> {
        let radius = simd_length(SIMD2(hook.x - rod.x, hook.z - rod.z))
        guard radius > 0.5 else { return hook }
        let angle = Self.angle(of: hook, from: rod) + distance / radius
        return [rod.x + radius * sin(angle), hook.y, rod.z - radius * cos(angle)]
    }

    private static func angle(of hook: SIMD3<Float>, from rod: SIMD3<Float>) -> Float {
        atan2(hook.x - rod.x, rod.z - hook.z)
    }
}
