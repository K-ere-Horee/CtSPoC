//
//  UnderwaterView.swift
//  World
//

import CoreGraphics
import Metal
import RealityKit
import simd

/// What the player sees through the lake's surface. The water is opaque, so whatever swims below it
/// is drawn separately, from the same eye, into a texture that `WaterShader.metal` bends and tints.
@MainActor
final class UnderwaterView {
    /// Things to show below the surface go in here instead of in the main scene.
    let content = Entity()
    let texture: TextureResource
    /// The entity whose material shows the texture.
    var surface: Entity?

    private static let width = 1280
    private static let height = 960
    /// Water bends the line of sight down, so the shader looks well below the edge of the screen.
    private static let extraHeight: Float = 1.6

    private let renderer: RealityRenderer
    private let camera = Entity()
    private let queue: MTLCommandQueue
    private let target: MTLTexture
    private let shown: LowLevelTexture
    private let rendered: MTLEvent
    private var frame: UInt64 = 0
    private var isShowing = false

    init?() {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: Self.width, height: Self.height, mipmapped: false
        )
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard
            let device = MTLCreateSystemDefaultDevice(),
            let queue = device.makeCommandQueue(),
            let target = device.makeTexture(descriptor: descriptor),
            let rendered = device.makeEvent(),
            let renderer = try? RealityRenderer(),
            let shown = try? LowLevelTexture(descriptor: .init(
                pixelFormat: .rgba16Float, width: Self.width, height: Self.height, textureUsage: .shaderRead
            )),
            let texture = try? TextureResource(from: shown)
        else { return nil }
        self.queue = queue
        self.target = target
        self.rendered = rendered
        self.renderer = renderer
        self.shown = shown
        self.texture = texture

        // The water shader needs plain light values, and an empty background to tell fish from water.
        renderer.cameraSettings.isToneMappingEnabled = false
        renderer.cameraSettings.colorBackground = .color(CGColor(red: 0, green: 0, blue: 0, alpha: 0))
        content.addChild(camera)
        renderer.entities.append(content)
        renderer.activeCamera = camera
    }

    /// Call after the main camera has moved. `depth` is how far down the content is, `nil` for none.
    func update(depth: Float?, eye: Entity?, deltaTime: Float) {
        guard let depth, let eye, var lens = eye.components[PerspectiveCameraComponent.self] else {
            if isShowing { setLook(.zero) }
            isShowing = false
            return
        }
        isShowing = true
        let halfHeight = tan(lens.fieldOfViewInDegrees * .pi / 360) * Self.extraHeight
        lens.fieldOfViewInDegrees = atan(halfHeight) * 360 / .pi
        camera.components.set(lens)
        camera.setTransformMatrix(eye.transformMatrix(relativeTo: nil), relativeTo: nil)

        frame += 1
        guard
            let output = try? RealityRenderer.CameraOutput(.singleProjection(colorTexture: target)),
            (try? renderer.updateAndRender(
                deltaTime: TimeInterval(deltaTime), cameraOutput: output,
                actionsAfterRender: [.signal(rendered, value: frame)]
            )) != nil,
            let commands = queue.makeCommandBuffer()
        else { return }
        commands.encodeWaitForEvent(rendered, value: frame)
        if let blit = commands.makeBlitCommandEncoder() {
            blit.copy(from: target, to: shown.replace(using: commands))
            blit.endEncoding()
        }
        commands.commit()

        setLook([depth, 0, halfHeight * Float(Self.width) / Float(Self.height), halfHeight])
    }

    /// Read by `belowSurface` in `WaterShader.metal`: depth, unused, and the lens's half extents.
    private func setLook(_ look: SIMD4<Float>) {
        surface?.forEachModelEntity { model, component in
            var component = component
            component.materials = component.materials.map { material in
                guard var water = material as? CustomMaterial else { return material }
                water.custom.value = look
                return water
            }
            model.components.set(component)
        }
    }
}
