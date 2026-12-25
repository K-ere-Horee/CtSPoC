//
//  RodRigController.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 17/07/26.
//

import RealityKit
import AppKit
import simd

@MainActor
struct RodRigController {

    private struct BoneWeight {
        let jointPath: String
        let weight: Float
        let restTranslation: SIMD3<Float>
    }

    // From rod_main.usdz's Skeleton.
    private static let rodBones: [BoneWeight] = [
        BoneWeight(jointPath: "Root", weight: 0, restTranslation: .zero),
        BoneWeight(jointPath: "Root/Handle", weight: 0, restTranslation: .zero),
        BoneWeight(jointPath: "Root/Handle/Rod_01", weight: 0.15, restTranslation: [0, 0.55, 0]),
        BoneWeight(jointPath: "Root/Handle/Rod_01/Rod_02", weight: 0.35, restTranslation: [0, 0.5, 0]),
        BoneWeight(jointPath: "Root/Handle/Rod_01/Rod_02/Rod_03", weight: 0.65, restTranslation: [0, 0.5, 0]),
        BoneWeight(jointPath: "Root/Handle/Rod_01/Rod_02/Rod_03/Tip", weight: 1.0, restTranslation: [0, 0.4, 0])
    ]

    // From rod_line.usdz's Skeleton.
    private static let lineBones: [BoneWeight] = [
        BoneWeight(jointPath: "Root", weight: 0, restTranslation: .zero),
        BoneWeight(jointPath: "Root/Anchor", weight: 0, restTranslation: .zero),
        BoneWeight(jointPath: "Root/Anchor/Line_01", weight: 0.2, restTranslation: [0, 0.15, 0]),
        BoneWeight(jointPath: "Root/Anchor/Line_01/Line_02", weight: 0.45, restTranslation: [0, 0.6, 0]),
        BoneWeight(jointPath: "Root/Anchor/Line_01/Line_02/Line_03", weight: 0.7, restTranslation: [0, 0.6, 0]),
        BoneWeight(jointPath: "Root/Anchor/Line_01/Line_02/Line_03/Line_04", weight: 1.0, restTranslation: [0, 0.6, 0])
    ]

    private static let tipJointPath = "Root/Handle/Rod_01/Rod_02/Rod_03/Tip"
    private static let handleJointPath = "Root/Handle"

    /// The tip bone's tail, not its head.
    private static let tipTailOffset: SIMD3<Float> = [0, 0.25, 0]

    /// Rotations add up along the chain, so keep this small.
    private static let bendPitchScale: Float = 0.085
    private static let bendRollScale: Float = 0.035

    /// Radians.
    private static let maxBendAnglePerJoint: Float = 0.35

    private static let maxLineSag: Float = 0.15
    private static let maxLineSagAnglePerJoint: Float = 0.35

    private static let bendSmoothing: Double = 0.25

    let root: Entity

    var tipPosition: SIMD3<Float>? { tipWorldPosition(offset: .zero) }

    var tipEndPosition: SIMD3<Float>? { tipWorldPosition(offset: Self.tipTailOffset) }

    /// Not a pinned entity: RealityKit drops the pin when the rod is hidden.
    private func tipWorldPosition(offset: SIMD3<Float>) -> SIMD3<Float>? {
        guard let rodModel, let tip = tipJointMatrix(in: rodModel) else { return nil }
        let position = tip * SIMD4<Float>(offset, 1)
        return rodModel.convert(position: [position.x, position.y, position.z], to: nil)
    }

    private var tipWorldOrientation: simd_quatf? {
        guard let rodModel, let tip = tipJointMatrix(in: rodModel) else { return nil }
        return rodModel.orientation(relativeTo: nil) * simd_quatf(tip)
    }

    private func tipJointMatrix(in rodModel: ModelEntity) -> simd_float4x4? {
        let jointNames = rodModel.jointNames
        let transforms = rodModel.jointTransforms
        var matrix = matrix_identity_float4x4
        for bone in Self.rodBones {
            guard let index = jointNames.firstIndex(of: bone.jointPath), index < transforms.count else { return nil }
            matrix *= transforms[index].matrix
        }
        return matrix
    }

    private let rodModel: ModelEntity?
    private let lineModel: ModelEntity?
    private let reelEntity: Entity?
    private var smoothedBendPitch: Double = 0
    private var smoothedBendRoll: Double = 0

    static func load() async -> RodRigController {
        let root = Entity()
        root.name = "RodRig"

        let rod = try? await Entity(named: "rod_main")
        let line = try? await Entity(named: "rod_line")

        var rodModel: ModelEntity?
        if let rod {
            root.addChild(rod)
            rodModel = findSkinnedModel(in: rod)
        }

        var lineModel: ModelEntity?
        if let line {
            root.addChild(line)
            lineModel = findSkinnedModel(in: line)

            if let rodModel {
                let tipPin = rodModel.pins.set(
                    named: "LineAttachPin",
                    skeletalJointName: tipJointPath,
                    position: tipTailOffset
                )
                line.attach(to: tipPin)

                // The asset has a ~90° rotation baked in.
                line.transform = Transform(scale: .one, rotation: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), translation: .zero)
            }
        }

        var reelEntity: Entity?
        if let rodModel {
            let reelPin = rodModel.pins.set(
                named: "ReelPin",
                skeletalJointName: handleJointPath,
                position: [0.05, 0.08, 0]
            )
            let reel = ModelEntity(
                mesh: .generateSphere(radius: 0.045),
                materials: [SimpleMaterial(color: .darkGray, isMetallic: true)]
            )
            reel.scale = [1, 0.45, 1]
            reel.attach(to: reelPin)
            reelEntity = reel
        }

        return RodRigController(
            root: root,
            rodModel: rodModel,
            lineModel: lineModel,
            reelEntity: reelEntity
        )
    }

    mutating func applyBend(pitch: Double, roll: Double) {
        smoothedBendPitch += (pitch - smoothedBendPitch) * Self.bendSmoothing
        smoothedBendRoll += (roll - smoothedBendRoll) * Self.bendSmoothing

        guard let rodModel else { return }
        let jointNames = rodModel.jointNames
        guard !jointNames.isEmpty else { return }

        var transforms = rodModel.jointTransforms
        for bone in Self.rodBones {
            let pitchAngle = clampedBendAngle(Float(smoothedBendPitch) * Self.bendPitchScale * bone.weight)
            let rollAngle = clampedBendAngle(Float(smoothedBendRoll) * Self.bendRollScale * bone.weight)
            let bend =
                simd_quatf(angle: pitchAngle, axis: [1, 0, 0]) *
                simd_quatf(angle: rollAngle, axis: [0, 0, 1])
            if let index = jointNames.firstIndex(of: bone.jointPath), index < transforms.count {
                transforms[index] = Transform(rotation: bend, translation: bone.restTranslation)
            }
        }
        rodModel.jointTransforms = transforms
    }

    private func clampedBendAngle(_ angle: Float) -> Float {
        max(-Self.maxBendAnglePerJoint, min(Self.maxBendAnglePerJoint, angle))
    }

    func applyLineTension(_ tension: Float) {
        guard let lineModel else { return }
        let jointNames = lineModel.jointNames
        guard !jointNames.isEmpty else { return }

        let tipWorldOrientation = self.tipWorldOrientation ?? simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        let sagAxis = tipWorldOrientation.inverse.act(SIMD3<Float>(1, 0, 0))

        let slack = max(0, min(1, 1 - tension))
        var transforms = lineModel.jointTransforms
        for bone in Self.lineBones {
            let angle = max(
                -Self.maxLineSagAnglePerJoint,
                min(Self.maxLineSagAnglePerJoint, Self.maxLineSag * slack * bone.weight)
            )
            let sag = simd_quatf(angle: angle, axis: sagAxis)
            if let index = jointNames.firstIndex(of: bone.jointPath), index < transforms.count {
                transforms[index] = Transform(rotation: sag, translation: bone.restTranslation)
            }
        }
        lineModel.jointTransforms = transforms
    }

    func setSkeletalLineVisible(_ visible: Bool) {
        lineModel?.isEnabled = visible
    }

    func applyReelSpin(reelSpeed: Float, isReeling: Bool, deltaTime: Float) {
        guard let reelEntity, isReeling else { return }
        let spinRate: Float = 6.0
        reelEntity.orientation = simd_quatf(angle: spinRate * reelSpeed * deltaTime, axis: [0, 1, 0]) * reelEntity.orientation
    }

    private static func findSkinnedModel(in entity: Entity) -> ModelEntity? {
        if let model = entity as? ModelEntity, !model.jointNames.isEmpty {
            return model
        }
        for child in entity.children {
            if let found = findSkinnedModel(in: child) {
                return found
            }
        }
        return nil
    }
}
