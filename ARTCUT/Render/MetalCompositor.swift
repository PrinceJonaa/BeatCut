// MetalCompositor.swift
// ARTCUT — Render Layer (WF-005)

import Foundation
import Metal
import CoreVideo

/// Metal-based frame compositor for transitions and effects.
/// IMPORTANT: All Metal work happens on a dedicated dispatch queue — never main thread.
class MetalCompositor {

    // MARK: - Types

    struct TransitionInfo {
        let type: String      // "crossDissolve", "flash", "blurPush", "passthrough"
        let progress: Float   // 0.0 … 1.0
    }

    enum CompositorError: Error {
        case deviceCreationFailed
        case commandQueueCreationFailed
        case libraryNotFound
        case pipelineCreationFailed(String)
        case textureCreationFailed
    }

    // MARK: - Private properties

    private let metalQueue = DispatchQueue(label: "com.artcut.metal", qos: .userInitiated)

    private let device: MTLDevice
    private let commandQueue: MTLCommandQueue
    private let library: MTLLibrary
    private var textureCache: CVMetalTextureCache?

    private var pipelineStates: [String: MTLComputePipelineState] = [:]

    // MARK: - Supported transition kernel names

    private static let transitionKernels: [String: String] = [
        "passthrough":   "passthrough",
        "crossDissolve": "crossDissolve",
        "flash":         "flash",
        "blurPush":      "blurPush"
    ]

    // MARK: - Init

    /// Creates the Metal device, command queue, and pipeline states on `metalQueue`.
    /// Throws if any Metal resource cannot be created.
    init() throws {
        // Capture Metal resources created on the dedicated queue.
        var createdDevice: MTLDevice?
        var createdQueue: MTLCommandQueue?
        var createdLibrary: MTLLibrary?
        var createdCache: CVMetalTextureCache?
        var createdPipelines: [String: MTLComputePipelineState] = [:]
        var initError: Error?

        metalQueue.sync {
            guard let dev = MTLCreateSystemDefaultDevice() else {
                initError = CompositorError.deviceCreationFailed
                return
            }
            createdDevice = dev

            guard let queue = dev.makeCommandQueue() else {
                initError = CompositorError.commandQueueCreationFailed
                return
            }
            createdQueue = queue

            guard let lib = dev.makeDefaultLibrary() else {
                initError = CompositorError.libraryNotFound
                return
            }
            createdLibrary = lib

            // Texture cache for CVPixelBuffer ↔ MTLTexture bridging
            var cache: CVMetalTextureCache?
            let status = CVMetalTextureCacheCreate(
                kCFAllocatorDefault, nil, dev, nil, &cache
            )
            if status == kCVReturnSuccess {
                createdCache = cache
            }

            // Build compute pipeline states for each transition kernel
            for (name, kernelName) in MetalCompositor.transitionKernels {
                guard let function = lib.makeFunction(name: kernelName) else {
                    initError = CompositorError.pipelineCreationFailed(kernelName)
                    return
                }
                do {
                    let pso = try dev.makeComputePipelineState(function: function)
                    createdPipelines[name] = pso
                } catch {
                    initError = CompositorError.pipelineCreationFailed(kernelName)
                    return
                }
            }
        }

        if let error = initError { throw error }

        self.device       = createdDevice!
        self.commandQueue = createdQueue!
        self.library      = createdLibrary!
        self.textureCache = createdCache
        self.pipelineStates = createdPipelines
    }

    // MARK: - Compositing

    /// Composites `inputTexture` with the given transition, returning a new texture.
    /// For two-input transitions (crossDissolve, flash, blurPush) an optional
    /// `secondTexture` can be provided; if nil the output fades to/from black.
    /// All GPU work is dispatched on `metalQueue`.
    func composite(
        inputTexture: MTLTexture,
        transition: TransitionInfo,
        progress: Float,
        secondTexture: MTLTexture? = nil
    ) -> MTLTexture? {
        var result: MTLTexture?

        metalQueue.sync {
            let width  = inputTexture.width
            let height = inputTexture.height

            // Create output texture
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: inputTexture.pixelFormat,
                width: width,
                height: height,
                mipmapped: false
            )
            descriptor.usage = [.shaderRead, .shaderWrite]
            descriptor.storageMode = .private

            guard let outputTexture = device.makeTexture(descriptor: descriptor) else {
                return
            }

            // Resolve the pipeline
            let kernelName = transition.type
            guard let pso = pipelineStates[kernelName] ?? pipelineStates["passthrough"] else {
                return
            }

            guard let commandBuffer = commandQueue.makeCommandBuffer(),
                  let encoder = commandBuffer.makeComputeCommandEncoder() else {
                return
            }

            encoder.setComputePipelineState(pso)

            // Texture bindings: input1 at 0, output at 1, input2 at 2
            encoder.setTexture(inputTexture, index: 0)
            encoder.setTexture(outputTexture, index: 1)

            if let second = secondTexture {
                encoder.setTexture(second, index: 2)
            } else {
                // Bind input as second texture (self-blend) when no second texture
                encoder.setTexture(inputTexture, index: 2)
            }

            // Progress uniform
            var prog = progress
            encoder.setBytes(&prog, length: MemoryLayout<Float>.size, index: 0)

            // Dispatch threadgroups
            let threadgroupSize = MTLSize(
                width: min(16, pso.maxTotalThreadsPerThreadgroup),
                height: min(16, pso.maxTotalThreadsPerThreadgroup / 16),
                depth: 1
            )
            let threadgroupCount = MTLSize(
                width:  (width  + threadgroupSize.width  - 1) / threadgroupSize.width,
                height: (height + threadgroupSize.height - 1) / threadgroupSize.height,
                depth: 1
            )

            encoder.dispatchThreadgroups(threadgroupCount, threadsPerThreadgroup: threadgroupSize)
            encoder.endEncoding()

            commandBuffer.commit()
            commandBuffer.waitUntilCompleted()

            result = outputTexture
        }

        return result
    }

    // MARK: - Helpers

    /// Creates an MTLTexture from a CVPixelBuffer via the texture cache.
    /// Must be called from `metalQueue` or dispatched onto it.
    func texture(from pixelBuffer: CVPixelBuffer) -> MTLTexture? {
        var result: MTLTexture?

        metalQueue.sync {
            guard let cache = textureCache else { return }

            let width  = CVPixelBufferGetWidth(pixelBuffer)
            let height = CVPixelBufferGetHeight(pixelBuffer)

            var cvTexture: CVMetalTexture?
            let status = CVMetalTextureCacheCreateTextureFromImage(
                kCFAllocatorDefault,
                cache,
                pixelBuffer,
                nil,
                .bgra8Unorm,
                width,
                height,
                0,
                &cvTexture
            )

            guard status == kCVReturnSuccess, let unwrapped = cvTexture else { return }
            result = CVMetalTextureGetTexture(unwrapped)
        }

        return result
    }
}
