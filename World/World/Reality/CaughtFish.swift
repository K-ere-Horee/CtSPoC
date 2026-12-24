//
//  CaughtFish.swift
//  World
//

import RealityKit
import simd

/// A fish held by its mouth: place the mouth and the body follows, however hard the clip thrashes.
///
/// The assets don't share an origin (some start at the snout, others mid-body) or even a head
/// direction, so everything is measured from the skeleton and mesh instead of configured per species.
@MainActor
final class CaughtFish: Catchable {
    let entity: Entity
    /// Mouth to tail tip in the asset's own units, before `scale`.
    let authoredLength: Float

    private let model: ModelEntity
    private let clip: AnimationResource?
    private var playback: AnimationPlaybackController?
    private let parents: [Int?]
    private let head: Int
    private let tail: Int
    private let mouthInHead: SIMD4<Float>
    private let modelToFish: simd_float4x4
    private let restTransforms: [Transform]
    /// Joints from behind the head to the tail, each with its parent's rotation at rest.
    private let spine: [(joint: Int, parentRotation: simd_quatf)]
    private let restAxis: SIMD3<Float>
    /// Tail-to-mouth direction, smoothed so the body hangs straight on average while it thrashes.
    private var bodyAxis: SIMD3<Float>
    private var motion = CatchMotion.thrashing
    private var phase: Float = 0
    private var speed: Float = 1

    /// Every asset is exported with its back along +Z.
    private static let dorsal: SIMD3<Float> = [0, 0, 1]

    init?(entity: Entity) {
        guard let model = Self.skinnedModel(in: entity) else { return nil }
        let names = model.jointNames
        func lastComponent(_ name: String) -> Substring { name.split(separator: "/").last ?? "" }
        guard
            let head = names.firstIndex(where: { lastComponent($0).hasPrefix("Head") }),
            let tail = names.firstIndex(where: { lastComponent($0).contains("Caudal") })
                ?? names.firstIndex(where: { lastComponent($0).contains("Tail") })
                ?? names.firstIndex(where: { lastComponent($0).hasPrefix("Hips") })
        else { return nil }

        self.entity = entity
        self.model = model
        self.head = head
        self.tail = tail
        clip = entity.availableAnimations.first
        restTransforms = model.jointTransforms
        let modelToFish = model.transformMatrix(relativeTo: entity)
        self.modelToFish = modelToFish
        let parents = names.map { name in
            name.lastIndex(of: "/").flatMap { names.firstIndex(of: String(name[..<$0])) }
        }
        self.parents = parents

        let rest = names.indices.map { modelToFish * Self.jointMatrix($0, transforms: model.jointTransforms, parents: parents) }
        let skin = Self.restPoints(of: model, joints: rest)
        let headPoints = skin.filter { $0.joint == head || names[$0.joint].hasPrefix(names[head] + "/") }.map(\.position)
        guard !headPoints.isEmpty else { return nil }

        let tailPosition = rest[tail].position
        let axis = simd_normalize(headPoints.reduce(.zero, +) / Float(headPoints.count) - tailPosition)
        let mouth = Self.mouth(in: headPoints, along: axis)
        mouthInHead = rest[head].inverse * SIMD4(mouth, 1)
        // Percentiles, because a few stray vertices of the sailfish follow a joint far from its body.
        let along = skin.map { simd_dot($0.position - mouth, axis) }.sorted()
        authoredLength = -along[along.count / 50]
        let restAxis = simd_normalize(mouth - tailPosition)
        self.restAxis = restAxis
        bodyAxis = restAxis

        let towardsHead = Set(Self.ancestors(of: head, parents: parents))
        spine = Self.ancestors(of: tail, parents: parents).filter { !towardsHead.contains($0) }.reversed().map { joint in
            let parent = parents[joint].map { rest[$0] } ?? modelToFish
            return (joint, Transform(matrix: parent).rotation)
        }
    }

    // MARK: - Animation

    func start(_ motion: CatchMotion) {
        self.motion = motion
        phase = 0
        bodyAxis = restAxis
        playback?.stop()
        playback = motion == .thrashing ? clip.map { entity.playAnimation($0.repeat()) } : nil
    }

    func setSpeed(_ speed: Float) {
        self.speed = speed
        playback?.speed = speed
    }

    func stop() {
        playback?.stop()
        playback = nil
        entity.isEnabled = false
    }

    /// A wave running down the spine, growing towards the tail. Also stands in for the thrashing of
    /// the one asset whose clip was exported without any movement.
    private func bendSpine(deltaTime: Float) {
        guard playback == nil else { return }
        phase += deltaTime * speed * 11
        let bend: Float = motion == .swimming ? 0.9 : 1.3
        var pose = restTransforms
        for (index, link) in spine.enumerated() {
            let along = Float(index) / Float(max(spine.count - 1, 1))
            let angle = bend / Float(spine.count) * (0.35 + 0.65 * along) * sin(phase - 2.6 * along)
            let turn = simd_quatf(angle: angle, axis: Self.dorsal)
            pose[link.joint].rotation = link.parentRotation.inverse * turn * link.parentRotation * restTransforms[link.joint].rotation
        }
        model.jointTransforms = pose
    }

    // MARK: - Posing

    func hold(mouthAt position: SIMD3<Float>, facing: SIMD3<Float>, back up: SIMD3<Float>, scale: Float, deltaTime: Float) {
        bendSpine(deltaTime: deltaTime)

        let transforms = model.jointTransforms
        let headMatrix = Self.jointMatrix(head, transforms: transforms, parents: parents)
        let mouth = (modelToFish * headMatrix * mouthInHead).xyz
        let tailPosition = (modelToFish * Self.jointMatrix(tail, transforms: transforms, parents: parents)).position
        let blend = 1 - exp(-4 * deltaTime)
        bodyAxis = simd_normalize(simd_mix(bodyAxis, simd_normalize(mouth - tailPosition), SIMD3(repeating: blend)))

        let rotation = Self.basis(forward: facing, up: up) * Self.basis(forward: bodyAxis, up: Self.dorsal).inverse
        entity.scale = SIMD3(repeating: scale)
        entity.orientation = rotation
        entity.position = position - rotation.act(mouth * scale)
    }

    private static func basis(forward: SIMD3<Float>, up: SIMD3<Float>) -> simd_quatf {
        let y = simd_normalize(forward)
        let x = simd_normalize(simd_cross(y, up))
        return simd_quatf(simd_float3x3(columns: (x, y, simd_cross(x, y))))
    }

    // MARK: - Measuring

    private static func skinnedModel(in entity: Entity) -> ModelEntity? {
        if let model = entity as? ModelEntity, !model.jointNames.isEmpty { return model }
        for child in entity.children {
            if let model = skinnedModel(in: child) { return model }
        }
        return nil
    }

    /// The joint itself and everything above it, nearest first.
    private static func ancestors(of joint: Int, parents: [Int?]) -> [Int] {
        [joint] + (parents[joint].map { ancestors(of: $0, parents: parents) } ?? [])
    }

    private static func jointMatrix(_ index: Int, transforms: [Transform], parents: [Int?]) -> simd_float4x4 {
        var matrix = transforms[index].matrix
        var parent = parents[index]
        while let current = parent {
            matrix = transforms[current].matrix * matrix
            parent = parents[current]
        }
        return matrix
    }

    /// Mesh points in the rest pose, each following the joint that moves it most.
    private static func restPoints(of model: ModelEntity, joints: [simd_float4x4]) -> [(position: SIMD3<Float>, joint: Int)] {
        guard let contents = model.model?.mesh.contents, let skeleton = contents.skeletons.first(where: { _ in true }) else { return [] }
        let bind = zip(joints, skeleton.joints).map { $0 * $1.inverseBindPoseMatrix }
        var points: [(position: SIMD3<Float>, joint: Int)] = []
        for part in contents.models.flatMap({ Array($0.parts) }) {
            guard let influences = part.jointInfluences else { continue }
            let all = influences.influences.elements
            let positions = part.positions.elements
            guard !positions.isEmpty else { continue }
            let perVertex = all.count / positions.count
            guard perVertex > 0 else { continue }
            for (vertex, position) in positions.enumerated() {
                let own = all[(vertex * perVertex)..<((vertex + 1) * perVertex)]
                guard let strongest = own.max(by: { $0.weight < $1.weight }), bind.indices.contains(strongest.jointIndex) else { continue }
                points.append(((bind[strongest.jointIndex] * SIMD4(position, 1)).xyz, strongest.jointIndex))
            }
        }
        return points
    }

    /// Centre of the last slice of the head that is still as thick as a mouth. On a marlin that
    /// skips the bill, which is thin all the way to its tip.
    private static func mouth(in head: [SIMD3<Float>], along axis: SIMD3<Float>) -> SIMD3<Float> {
        let distances = head.map { simd_dot($0, axis) }
        guard let front = distances.max(), let back = distances.min(), front > back else { return head[0] }
        let count = 24
        var slices = Array(repeating: [SIMD3<Float>](), count: count)
        for (point, distance) in zip(head, distances) {
            slices[min(count - 1, Int((distance - back) / (front - back) * Float(count)))].append(point)
        }
        let measured = slices.filter { !$0.isEmpty }.map { slice in
            let centre = slice.reduce(.zero, +) / Float(slice.count)
            return (centre: centre, radius: slice.map { simd_distance($0, centre) }.max() ?? 0)
        }
        let thickest = measured.map(\.radius).max() ?? 0
        return measured.last { $0.radius > thickest * 0.3 }?.centre ?? head[0]
    }
}

private extension SIMD4<Float> {
    var xyz: SIMD3<Float> { [x, y, z] }
}

private extension simd_float4x4 {
    var position: SIMD3<Float> { columns.3.xyz }
}
