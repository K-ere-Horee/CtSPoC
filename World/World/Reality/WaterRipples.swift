//
//  WaterRipples.swift
//  World
//

import Metal
import RealityKit
import simd

/// Simulated waves on the part of the lake the hook can reach. Everything that touches the water
/// pushes on it, and the rings, wakes and their overlaps follow from the simulation.
@MainActor
final class WaterRipples {
    /// Must match `rippleOrigin` and `rippleSize` in `WaterShader.metal`.
    private static let origin: SIMD2<Float> = [-16, -37]
    private static let size: Float = 32
    private static let cells = 512
    private static let step: Float = 1 / 60
    private static let maximumDrops = 16
    /// How long a push keeps the simulation running; the waves have died down by then.
    private static let settleTime: Float = 9

    /// Same layout as `RippleDrop` in `WaterRipples.metal`.
    private struct Drop {
        var cell: SIMD2<Float>
        var radius: Float
        var push: Float
        var foam: Float
    }

    let texture: TextureResource

    private let queue: MTLCommandQueue
    private let stepPipeline: MTLComputePipelineState
    private let surfacePipeline: MTLComputePipelineState
    private let surface: LowLevelTexture
    private var states: [MTLTexture]
    private var drops: [Drop] = []
    private var unspentTime: Float = 0
    private var activeTime: Float = 0

    init?() {
        guard
            let device = MTLCreateSystemDefaultDevice(),
            let queue = device.makeCommandQueue(),
            let library = try? ShaderLibrary.shared(),
            let stepFunction = library.makeFunction(name: "rippleStep"),
            let surfaceFunction = library.makeFunction(name: "rippleSurface"),
            let stepPipeline = try? device.makeComputePipelineState(function: stepFunction),
            let surfacePipeline = try? device.makeComputePipelineState(function: surfaceFunction),
            let surface = try? LowLevelTexture(descriptor: .init(
                pixelFormat: .rgba16Float,
                width: Self.cells,
                height: Self.cells,
                textureUsage: [.shaderRead, .shaderWrite]
            )),
            let texture = try? TextureResource(from: surface)
        else { return nil }

        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: Self.cells, height: Self.cells, mipmapped: false
        )
        descriptor.usage = [.shaderRead, .shaderWrite]
        let states = (0..<2).compactMap { _ in device.makeTexture(descriptor: descriptor) }
        guard states.count == 2 else { return nil }
        let empty = [UInt8](repeating: 0, count: Self.cells * Self.cells * 16)
        for state in states {
            state.replace(
                region: MTLRegionMake2D(0, 0, Self.cells, Self.cells),
                mipmapLevel: 0, withBytes: empty, bytesPerRow: Self.cells * 16
            )
        }

        self.queue = queue
        self.stepPipeline = stepPipeline
        self.surfacePipeline = surfacePipeline
        self.surface = surface
        self.texture = texture
        self.states = states
        activeTime = Self.step
    }

    /// Pushes the surface by `push` metres (negative is down) within `radius` metres.
    func push(at position: SIMD3<Float>, radius: Float, by push: Float, foam: Float = 0) {
        guard drops.count < Self.maximumDrops else { return }
        let cellSize = Self.size / Float(Self.cells)
        let cell = (SIMD2(position.x, position.z) - Self.origin) / cellSize
        drops.append(Drop(cell: cell, radius: max(radius / cellSize, 1.5), push: push, foam: foam))
        activeTime = Self.settleTime
    }

    func update(deltaTime: Float) {
        guard activeTime > 0 else { return }
        activeTime -= deltaTime
        unspentTime = min(unspentTime + deltaTime, Self.step * 4)
        let steps = Int(unspentTime / Self.step)
        guard steps > 0, let commands = queue.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder() else { return }
        unspentTime -= Float(steps) * Self.step

        encoder.setComputePipelineState(stepPipeline)
        for index in 0..<steps {
            var active = index == 0 && !drops.isEmpty ? drops : [Drop(cell: .zero, radius: 1, push: 0, foam: 0)]
            var count = UInt32(active.count)
            encoder.setTextures(states, range: 0..<2)
            encoder.setBytes(&active, length: MemoryLayout<Drop>.stride * active.count, index: 0)
            encoder.setBytes(&count, length: MemoryLayout<UInt32>.size, index: 1)
            dispatch(encoder, stepPipeline)
            states.swapAt(0, 1)
        }
        drops.removeAll(keepingCapacity: true)

        var cellSize = Self.size / Float(Self.cells)
        encoder.setComputePipelineState(surfacePipeline)
        encoder.setTexture(states[0], index: 0)
        encoder.setTexture(surface.replace(using: commands), index: 1)
        encoder.setBytes(&cellSize, length: MemoryLayout<Float>.size, index: 0)
        dispatch(encoder, surfacePipeline)
        encoder.endEncoding()
        commands.commit()
    }

    private func dispatch(_ encoder: MTLComputeCommandEncoder, _ pipeline: MTLComputePipelineState) {
        encoder.dispatchThreads(
            MTLSize(width: Self.cells, height: Self.cells, depth: 1),
            threadsPerThreadgroup: MTLSize(width: pipeline.threadExecutionWidth, height: 8, depth: 1)
        )
    }
}
