// LiquidGlassCompositor.swift
// ARTCUT — Render Layer (WF-005)

import Foundation
import CoreVideo
import Accelerate
import Metal

/// iOS 26 Liquid Glass effect compositor for export.
/// Applies a frosted-glass simulation to video frames during render.
@available(iOS 26.0, *)
class LiquidGlassCompositor {

    // MARK: - Private properties

    private let metalQueue = DispatchQueue(label: "com.artcut.liquidglass", qos: .userInitiated)
    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?

    // MARK: - Init

    init() {
        var dev: MTLDevice?
        var queue: MTLCommandQueue?
        let mq = metalQueue
        mq.sync {
            dev = MTLCreateSystemDefaultDevice()
            queue = dev?.makeCommandQueue()
        }
        self.device = dev
        self.commandQueue = queue
    }

    // MARK: - Effect

    /// Applies a subtle frosted glass effect to the given pixel buffer.
    ///
    /// - Parameters:
    ///   - pixelBuffer: The source frame.
    ///   - intensity: Effect strength from 0.0 (none) to 1.0 (full).
    /// - Returns: A new pixel buffer with the effect applied, or nil on failure.
    func applyEffect(to pixelBuffer: CVPixelBuffer, intensity: Float) -> CVPixelBuffer? {
        let clampedIntensity = min(max(intensity, 0.0), 1.0)
        guard clampedIntensity > 0.001 else {
            // Intensity too low — return the original buffer as-is
            return pixelBuffer
        }

        let width  = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let pixelFormat = CVPixelBufferGetPixelFormatType(pixelBuffer)

        // Create output pixel buffer
        var outputBuffer: CVPixelBuffer?
        let attrs: [String: Any] = [
            kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
        ]
        let status = CVPixelBufferCreate(
            kCFAllocatorDefault,
            width,
            height,
            pixelFormat,
            attrs as CFDictionary,
            &outputBuffer
        )
        guard status == kCVReturnSuccess, let output = outputBuffer else {
            return nil
        }

        // Lock both buffers
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        CVPixelBufferLockBaseAddress(output, [])
        defer {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)
            CVPixelBufferUnlockBaseAddress(output, [])
        }

        guard let srcBase = CVPixelBufferGetBaseAddress(pixelBuffer),
              let dstBase = CVPixelBufferGetBaseAddress(output) else {
            return nil
        }

        let srcBytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let dstBytesPerRow = CVPixelBufferGetBytesPerRow(output)

        // Use Accelerate (vImage) for a box blur to simulate frosted glass
        var srcBuffer = vImage_Buffer(
            data: srcBase,
            height: vImagePixelCount(height),
            width: vImagePixelCount(width),
            rowBytes: srcBytesPerRow
        )
        var dstBuffer = vImage_Buffer(
            data: dstBase,
            height: vImagePixelCount(height),
            width: vImagePixelCount(width),
            rowBytes: dstBytesPerRow
        )

        // Blur kernel size based on intensity (must be odd, minimum 3)
        let maxKernel: UInt32 = 51
        var kernelSize = UInt32(Float(maxKernel) * clampedIntensity)
        if kernelSize < 3 { kernelSize = 3 }
        if kernelSize % 2 == 0 { kernelSize += 1 }

        // Apply tent (triangle) blur for a softer frosted look
        let error = vImageTentConvolve_ARGB8888(
            &srcBuffer,
            &dstBuffer,
            nil,
            0, 0,
            kernelSize,
            kernelSize,
            nil,
            vImage_Flags(kvImageEdgeExtend)
        )

        guard error == kvImageNoError else {
            return nil
        }

        // Blend the blurred result with the original based on intensity
        // to allow partial frosting. We composite: out = lerp(src, blurred, intensity)
        if clampedIntensity < 1.0 {
            let srcPtr  = srcBase.assumingMemoryBound(to: UInt8.self)
            let dstPtr  = dstBase.assumingMemoryBound(to: UInt8.self)
            let totalBytes = height * dstBytesPerRow
            let alpha = clampedIntensity
            let invAlpha = 1.0 - alpha

            for i in 0..<totalBytes {
                let blurred  = Float(dstPtr[i])
                let original = Float(srcPtr[i])
                dstPtr[i] = UInt8(min(255.0, max(0.0, original * invAlpha + blurred * alpha)))
            }
        }

        return output
    }
}
