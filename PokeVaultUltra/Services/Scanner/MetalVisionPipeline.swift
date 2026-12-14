import Foundation
import Metal
import CoreVideo
import CoreGraphics
import simd

/// Quality Gate output computed directly on GPU (Metal Zero-Copy)
struct GPUFrameQuality: Sendable {
    let sharpnessScore: Double   // Mean scaled Laplacian response (higher = sharper)
    let glareRatio: Double       // 0.0...1.0 fraction of specular glare pixels
    let isBlurry: Bool
    let hasExcessiveGlare: Bool
    let userHint: String?

    static let pass = GPUFrameQuality(
        sharpnessScore: 100,
        glareRatio: 0,
        isBlurry: false,
        hasExcessiveGlare: false,
        userHint: nil
    )
}

/// Thermal Governor — dynamically scales scan cadence for 4h+ marathon scanning without overheating
final class ThermalGovernor: @unchecked Sendable {
    static let shared = ThermalGovernor()

    struct Profile: Sendable {
        let minFrameInterval: CFAbsoluteTime
        let label: String
        let allowAutoInference: Bool
        let allowLiveCentering: Bool
    }

    var currentState: ProcessInfo.ThermalState {
        ProcessInfo.processInfo.thermalState
    }

    var currentProfile: Profile {
        switch currentState {
        case .nominal:
            return Profile(minFrameInterval: 0.14, label: "Nominal · 100%", allowAutoInference: true, allowLiveCentering: true)
        case .fair:
            return Profile(minFrameInterval: 0.22, label: "Tiède · Eco", allowAutoInference: true, allowLiveCentering: false)
        case .serious:
            return Profile(minFrameInterval: 0.40, label: "Chaud · 10 Hz", allowAutoInference: true, allowLiveCentering: false)
        case .critical:
            return Profile(minFrameInterval: 1.0, label: "Surchauffe · Pause", allowAutoInference: false, allowLiveCentering: false)
        @unknown default:
            return Profile(minFrameInterval: 0.20, label: "Auto", allowAutoInference: true, allowLiveCentering: true)
        }
    }
}

/// Zero-Copy Metal Vision Pipeline (CVPixelBuffer -> CVMetalTextureCache -> MTLTexture -> Quality Gate)
final class MetalVisionPipeline: @unchecked Sendable {
    static let shared = MetalVisionPipeline()

    private struct QualityStatsBuffer {
        var laplacianSum: UInt32 = 0
        var glarePixels: UInt32 = 0
        var totalPixels: UInt32 = 0
    }

    private let device: MTLDevice?
    private let commandQueue: MTLCommandQueue?
    private var textureCache: CVMetalTextureCache?
    private let qualityGatePipeline: MTLComputePipelineState?
    private let glareSuppressionPipeline: MTLComputePipelineState?

    var isGPUAvailable: Bool {
        device != nil && commandQueue != nil && qualityGatePipeline != nil
    }

    private init() {
        guard let dev = MTLCreateSystemDefaultDevice(),
              let queue = dev.makeCommandQueue() else {
            self.device = nil
            self.commandQueue = nil
            self.qualityGatePipeline = nil
            self.glareSuppressionPipeline = nil
            return
        }
        self.device = dev
        self.commandQueue = queue

        var cache: CVMetalTextureCache?
        CVMetalTextureCacheCreate(kCFAllocatorDefault, nil, dev, nil, &cache)
        self.textureCache = cache

        let library = dev.makeDefaultLibrary() ?? (try? dev.makeLibrary(source: Self.runtimeMetalSource, options: nil))
        if let library {
            if let qFn = library.makeFunction(name: "quality_gate_kernel") {
                self.qualityGatePipeline = try? dev.makeComputePipelineState(function: qFn)
            } else {
                self.qualityGatePipeline = nil
            }
            if let gFn = library.makeFunction(name: "glare_suppression_kernel") {
                self.glareSuppressionPipeline = try? dev.makeComputePipelineState(function: gFn)
            } else {
                self.glareSuppressionPipeline = nil
            }
        } else {
            self.qualityGatePipeline = nil
            self.glareSuppressionPipeline = nil
        }
    }

    private static let runtimeMetalSource = """
    #include <metal_stdlib>
    using namespace metal;
    struct QualityStats { atomic_uint laplacianSum; atomic_uint glarePixels; atomic_uint totalPixels; };
    kernel void quality_gate_kernel(texture2d<half, access::read> inTexture [[texture(0)]], device QualityStats &stats [[buffer(0)]], uint2 gid [[thread_position_in_grid]]) {
        uint width = inTexture.get_width(); uint height = inTexture.get_height();
        uint x = gid.x * 2 + 1; uint y = gid.y * 2 + 1;
        if (x + 1 >= width || y + 1 >= height) { return; }
        half4 c = inTexture.read(uint2(x, y)); half4 u = inTexture.read(uint2(x, y - 1));
        half4 d = inTexture.read(uint2(x, y + 1)); half4 l = inTexture.read(uint2(x - 1, y)); half4 r = inTexture.read(uint2(x + 1, y));
        half3 k = half3(0.299h, 0.587h, 0.114h);
        float lap = fabs(float(dot(u.rgb, k) + dot(d.rgb, k) + dot(l.rgb, k) + dot(r.rgb, k) - 4.0h * dot(c.rgb, k)));
        atomic_fetch_add_explicit(&stats.laplacianSum, uint(clamp(lap * 1000.0f, 0.0f, 65535.0f)), memory_order_relaxed);
        atomic_fetch_add_explicit(&stats.totalPixels, 1u, memory_order_relaxed);
        half lumC = dot(c.rgb, k); half maxC = max(c.r, max(c.g, c.b)); half minC = min(c.r, min(c.g, c.b));
        half sat = (maxC > 0.001h) ? ((maxC - minC) / maxC) : 0.0h;
        if (lumC > 0.94h && sat < 0.14h) { atomic_fetch_add_explicit(&stats.glarePixels, 1u, memory_order_relaxed); }
    }
    kernel void glare_suppression_kernel(texture2d<half, access::read> inTexture [[texture(0)]], texture2d<half, access::write> outTexture [[texture(1)]], uint2 gid [[thread_position_in_grid]]) {
        if (gid.x >= outTexture.get_width() || gid.y >= outTexture.get_height()) { return; }
        half4 c = inTexture.read(gid); half lum = dot(c.rgb, half3(0.299h, 0.587h, 0.114h));
        half maxC = max(c.r, max(c.g, c.b)); half minC = min(c.r, min(c.g, c.b));
        half sat = (maxC > 0.001h) ? ((maxC - minC) / maxC) : 0.0h;
        half3 rgb = c.rgb;
        if (lum > 0.88h && sat < 0.18h) { rgb *= ((0.82h + (lum - 0.88h) * 0.35h) / max(lum, 0.001h)); }
        else { rgb = clamp((rgb - 0.5h) * 1.12h + 0.5h, 0.0h, 1.0h); }
        outTexture.write(half4(rgb, c.a), gid);
    }
    """

    /// Evaluates sharpness and specular glare directly on GPU with Zero-Copy CVMetalTextureCache binding.
    func evaluateQuality(pixelBuffer: CVPixelBuffer) -> GPUFrameQuality {
        guard let device,
              let commandQueue,
              let cache = textureCache,
              let pipeline = qualityGatePipeline else {
            return .pass
        }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        guard width >= 64, height >= 64 else { return .pass }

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
        guard status == kCVReturnSuccess,
              let cvTex = cvTexture,
              let metalTexture = CVMetalTextureGetTexture(cvTex) else {
            return .pass
        }

        var zeroStats = QualityStatsBuffer()
        guard let statsBuffer = device.makeBuffer(
            bytes: &zeroStats,
            length: MemoryLayout<QualityStatsBuffer>.stride,
            options: .storageModeShared
        ),
              let cmdBuf = commandQueue.makeCommandBuffer(),
              let encoder = cmdBuf.makeComputeCommandEncoder() else {
            return .pass
        }

        encoder.setComputePipelineState(pipeline)
        encoder.setTexture(metalTexture, index: 0)
        encoder.setBuffer(statsBuffer, offset: 0, index: 0)

        let gridW = max(1, (width - 2) / 2)
        let gridH = max(1, (height - 2) / 2)
        let tgW = min(16, pipeline.threadExecutionWidth)
        let tgH = max(1, min(16, pipeline.maxTotalThreadsPerThreadgroup / tgW))
        let threadsPerGroup = MTLSize(width: tgW, height: tgH, depth: 1)
        let threadgroups = MTLSize(
            width: (gridW + tgW - 1) / tgW,
            height: (gridH + tgH - 1) / tgH,
            depth: 1
        )
        encoder.dispatchThreadgroups(threadgroups, threadsPerThreadgroup: threadsPerGroup)
        encoder.endEncoding()
        cmdBuf.commit()
        cmdBuf.waitUntilCompleted()

        let result = statsBuffer.contents().bindMemory(to: QualityStatsBuffer.self, capacity: 1).pointee
        let total = max(1.0, Double(result.totalPixels))
        let meanLap = Double(result.laplacianSum) / total
        let glare = Double(result.glarePixels) / total

        let blurry = meanLap < 14.0
        let tooMuchGlare = glare > 0.28
        let hint: String? = tooMuchGlare
            ? "Reflet fort détecté — incline légèrement la carte"
            : (blurry ? "Image floue — stabilise 0,2 s" : nil)

        return GPUFrameQuality(
            sharpnessScore: meanLap,
            glareRatio: glare,
            isBlurry: blurry,
            hasExcessiveGlare: tooMuchGlare,
            userHint: hint
        )
    }
}

/// ByteTrack-inspired temporal tracker with 2D smoothing & anti-double-scan cooldown per physical card
struct CardByteTracker: Sendable {
    enum TrackState: Sendable, Equatable {
        case acquiring
        case locked(cardId: String)
        case cooldown(cardId: String)
    }

    struct Track: Sendable {
        let id: Int
        var box: CGRect
        var state: TrackState
        var missedFrames: Int
        var seenFrames: Int
    }

    private var nextId: Int = 1
    private var tracks: [Track] = []
    private let maxMissedFrames: Int = 15

    mutating func update(detectedBox: CGRect?) -> Track? {
        guard let box = detectedBox else {
            for i in tracks.indices {
                tracks[i].missedFrames += 1
            }
            tracks.removeAll { $0.missedFrames > maxMissedFrames }
            return nil
        }

        // Find best IoU match among active tracks
        var bestIdx: Int?
        var bestIoU: CGFloat = 0.28
        for i in tracks.indices {
            let iou = Self.iou(tracks[i].box, box)
            if iou > bestIoU {
                bestIoU = iou
                bestIdx = i
            }
        }

        if let idx = bestIdx {
            // Exponential smoothing (lightweight 2D Kalman approximation)
            let alpha: CGFloat = 0.45
            let old = tracks[idx].box
            tracks[idx].box = CGRect(
                x: old.origin.x * (1 - alpha) + box.origin.x * alpha,
                y: old.origin.y * (1 - alpha) + box.origin.y * alpha,
                width: old.width * (1 - alpha) + box.width * alpha,
                height: old.height * (1 - alpha) + box.height * alpha
            )
            tracks[idx].missedFrames = 0
            tracks[idx].seenFrames += 1
            for i in tracks.indices where i != idx {
                tracks[i].missedFrames += 1
            }
            tracks.removeAll { $0.missedFrames > maxMissedFrames }
            return tracks.first { $0.id == tracks[safe: idx]?.id } ?? tracks.first
        } else {
            let newTrack = Track(id: nextId, box: box, state: .acquiring, missedFrames: 0, seenFrames: 1)
            nextId += 1
            tracks.append(newTrack)
            return newTrack
        }
    }

    mutating func markCooldown(trackId: Int, cardId: String) {
        if let idx = tracks.firstIndex(where: { $0.id == trackId }) {
            tracks[idx].state = .cooldown(cardId: cardId)
        }
    }

    func isInCooldown(trackId: Int, cardId: String) -> Bool {
        guard let t = tracks.first(where: { $0.id == trackId }) else { return false }
        return t.state == .cooldown(cardId: cardId)
    }

    mutating func reset() {
        tracks.removeAll()
    }

    static func iou(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let inter = a.intersection(b)
        if inter.isNull || inter.isEmpty { return 0 }
        let interArea = inter.width * inter.height
        let unionArea = (a.width * a.height) + (b.width * b.height) - interArea
        return unionArea > 0 ? (interArea / unionArea) : 0
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
