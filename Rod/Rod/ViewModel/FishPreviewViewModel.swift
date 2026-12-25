//
//  FishPreviewViewModel.swift
//  Rod
//

import ARKit
import Combine
import RealityKit
import Shared
import SwiftUI

@MainActor
final class FishPreviewViewModel: ObservableObject {

    @Published private(set) var species: [FishSpecies] = []

    @Published private(set) var selectedSpecies: FishSpecies?
    @Published var isInfoCardVisible = false
    @Published private(set) var isPlaced = false
    @Published var loadError: String?
    @Published var useTrueScale = true

    #if DEBUG
    @Published private(set) var debugRotationDegrees: SIMD3<Float> = .zero
    #endif

    private var anchorEntity: AnchorEntity?
    private var fishEntity: Entity?
    private weak var arView: ARView?

    private static let compactDisplayLengthMeters: Float = 1.1

    private let caughtSpeciesStore = CaughtSpeciesStore()

    init() {
        refreshSpecies()
    }

    func refreshSpecies() {
        #if DEBUG
        species = FishCatalog.all
        #else
        let caughtIDs = caughtSpeciesStore.caughtSpeciesIDs
        species = FishCatalog.all.filter { caughtIDs.contains($0.id) }
        #endif
        if let selectedSpecies, species.contains(where: { $0.id == selectedSpecies.id }) {
            return
        }
        selectedSpecies = species.first
    }

    func placeFish(at transform: simd_float4x4, in arView: ARView) {
        guard !isPlaced, selectedSpecies != nil else { return }
        self.arView = arView

        let anchor = AnchorEntity(world: transform)
        arView.scene.addAnchor(anchor)
        addFillLight(to: anchor)
        anchorEntity = anchor
        isPlaced = true

        Task { await loadAndAttachFish() }
    }

    private func addFillLight(to anchor: AnchorEntity) {
        let sun = Entity()
        var directional = DirectionalLightComponent()
        directional.color = .white
        directional.intensity = 1500
        sun.components.set(directional)
        sun.position = SIMD3<Float>(0, 1.2, 0.6)
        sun.look(at: .zero, from: sun.position, relativeTo: anchor)
        anchor.addChild(sun)

        let fill = Entity()
        var point = PointLightComponent()
        point.color = .white
        point.intensity = 800
        point.attenuationRadius = 5
        fill.components.set(point)
        fill.position = SIMD3<Float>(0, 0.6, -0.4)
        anchor.addChild(fill)
    }

    func selectSpecies(_ newSpecies: FishSpecies) {
        guard newSpecies.id != selectedSpecies?.id else { return }
        selectedSpecies = newSpecies
        isInfoCardVisible = false
        guard isPlaced else { return }
        Task { await loadAndAttachFish() }
    }

    func handleTap(on entity: Entity) {
        guard let fishEntity, isDescendant(entity, of: fishEntity) else { return }
        isInfoCardVisible = true
    }

    func toggleTrueScale() {
        useTrueScale.toggle()
        guard isPlaced else { return }
        Task { await loadAndAttachFish() }
    }

    func reset() {
        if let anchorEntity {
            arView?.scene.removeAnchor(anchorEntity)
        }
        anchorEntity = nil
        fishEntity = nil
        arView = nil
        isPlaced = false
        isInfoCardVisible = false
        loadError = nil
    }

    private func loadAndAttachFish() async {
        guard let anchorEntity, let selectedSpecies, let assetName = selectedSpecies.previewAssetName else {
            loadError = selectedSpecies.map { "No preview model available for \($0.name)." }
            return
        }

        anchorEntity.children.removeAll()
        fishEntity = nil

        do {
            let entity = try await Entity(named: assetName)
            entity.generateCollisionShapes(recursive: true)
            entity.components.set(InputTargetComponent())

            let scale = realisticScale(for: entity, species: selectedSpecies)
            entity.scale = SIMD3<Float>(repeating: scale)
            entity.orientation = Self.previewOrientationCorrection(for: selectedSpecies)

            if let animation = entity.availableAnimations.first {
                entity.playAnimation(animation.repeat())
            }

            anchorEntity.addChild(entity)
            fishEntity = entity
            loadError = nil
            #if DEBUG
            applyDebugRotation()
            #endif
        } catch {
            loadError = "Couldn't load \(selectedSpecies.name): \(error.localizedDescription)"
        }
    }

    #if DEBUG
    func adjustDebugRotation(axis: Axis3D, by degreesDelta: Float) {
        switch axis {
        case .x: debugRotationDegrees.x += degreesDelta
        case .y: debugRotationDegrees.y += degreesDelta
        case .z: debugRotationDegrees.z += degreesDelta
        }
        applyDebugRotation()
    }

    func resetDebugRotation() {
        debugRotationDegrees = .zero
        applyDebugRotation()
    }

    private func applyDebugRotation() {
        let radians = debugRotationDegrees * (Float.pi / 180)
        let qx = simd_quatf(angle: radians.x, axis: SIMD3<Float>(1, 0, 0))
        let qy = simd_quatf(angle: radians.y, axis: SIMD3<Float>(0, 1, 0))
        let qz = simd_quatf(angle: radians.z, axis: SIMD3<Float>(0, 0, 1))
        let baseCorrection = selectedSpecies.map(Self.previewOrientationCorrection) ?? simd_quatf()
        fishEntity?.orientation = baseCorrection * (qz * qy * qx)
    }

    enum Axis3D {
        case x, y, z
    }
    #endif

    /// Measured from the mesh: the assets' units differ.
    private func realisticScale(for entity: Entity, species: FishSpecies) -> Float {
        let extents = entity.visualBounds(relativeTo: nil).extents
        let nativeLength = max(extents.x, max(extents.y, extents.z))
        guard nativeLength > 0 else { return 1.0 }

        let realisticLengthMeters = Float(
            (species.lengthRange.min + species.lengthRange.max) / 2
        ) / 100

        let targetLengthMeters = useTrueScale
            ? realisticLengthMeters
            : min(realisticLengthMeters, Self.compactDisplayLengthMeters)

        return targetLengthMeters / nativeLength
    }

    /// Every species except Sailfish is exported backwards.
    private static func previewOrientationCorrection(for species: FishSpecies) -> simd_quatf {
        guard species.id != "sailfish" else { return simd_quatf() }
        return simd_quatf(angle: .pi, axis: SIMD3<Float>(0, 1, 0))
    }

    private func isDescendant(_ entity: Entity, of root: Entity) -> Bool {
        var current: Entity? = entity
        while let candidate = current {
            if candidate === root { return true }
            current = candidate.parent
        }
        return false
    }
}
