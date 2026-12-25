//
//  FishPreviewARViewContainer.swift
//  Rod
//

import ARKit
import RealityKit
import SwiftUI

struct FishPreviewARViewContainer: UIViewRepresentable {

    @ObservedObject var viewModel: FishPreviewViewModel

    func makeUIView(context: Context) -> ARView {
        let arView = ARView(frame: .zero)

        let configuration = ARWorldTrackingConfiguration()
        configuration.planeDetection = [.horizontal]
        configuration.environmentTexturing = .automatic
        arView.session.run(configuration)

        // Explicit lights only: ARKit's ambient estimate overexposed pale fish.

        let coachingOverlay = ARCoachingOverlayView()
        coachingOverlay.session = arView.session
        coachingOverlay.goal = .horizontalPlane
        coachingOverlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        coachingOverlay.frame = arView.bounds
        arView.addSubview(coachingOverlay)

        let tapGesture = UITapGestureRecognizer(
            target: context.coordinator,
            action: #selector(Coordinator.handleTap(_:))
        )
        arView.addGestureRecognizer(tapGesture)
        context.coordinator.arView = arView

        return arView
    }

    func updateUIView(_ uiView: ARView, context: Context) {
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) {
        uiView.session.pause()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(viewModel: viewModel)
    }

    @MainActor
    final class Coordinator: NSObject {
        let viewModel: FishPreviewViewModel
        weak var arView: ARView?

        init(viewModel: FishPreviewViewModel) {
            self.viewModel = viewModel
        }

        @objc func handleTap(_ recognizer: UITapGestureRecognizer) {
            guard let arView else { return }
            let point = recognizer.location(in: arView)

            guard viewModel.isPlaced else {
                guard let result = arView.raycast(
                    from: point,
                    allowing: .estimatedPlane,
                    alignment: .horizontal
                ).first else { return }
                viewModel.placeFish(at: result.worldTransform, in: arView)
                return
            }

            guard let tappedEntity = arView.entity(at: point) else { return }
            viewModel.handleTap(on: tappedEntity)
        }
    }
}
