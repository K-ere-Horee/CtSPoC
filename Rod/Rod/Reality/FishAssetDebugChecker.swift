//
//  FishAssetDebugChecker.swift
//  Rod
//

import Foundation
import RealityKit
import Shared

#if DEBUG
struct FishAssetCheckResult: Identifiable {
    let id: String
    let name: String
    let passed: Bool
    let animationCount: Int
    let errorDescription: String?
}

@MainActor
enum FishAssetDebugChecker {
    static func verifyAll() async -> [FishAssetCheckResult] {
        var results: [FishAssetCheckResult] = []
        for species in FishCatalog.all {
            guard let assetName = species.previewAssetName else {
                results.append(
                    FishAssetCheckResult(
                        id: species.id,
                        name: species.name,
                        passed: false,
                        animationCount: 0,
                        errorDescription: "No previewAssetName configured"
                    )
                )
                continue
            }

            do {
                let entity = try await Entity(named: assetName)
                results.append(
                    FishAssetCheckResult(
                        id: species.id,
                        name: species.name,
                        passed: true,
                        animationCount: entity.availableAnimations.count,
                        errorDescription: nil
                    )
                )
            } catch {
                results.append(
                    FishAssetCheckResult(
                        id: species.id,
                        name: species.name,
                        passed: false,
                        animationCount: 0,
                        errorDescription: error.localizedDescription
                    )
                )
            }
        }
        return results
    }
}
#endif
