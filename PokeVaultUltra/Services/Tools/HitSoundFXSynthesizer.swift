import Foundation
import AVFoundation

// MARK: - Zero-Dependency Synthesized PCM WAV Sound FX (Gling & Maxi Hit > 50 €)

final class HitSoundFXSynthesizer: @unchecked Sendable {
    static let shared = HitSoundFXSynthesizer()

    private let lock = NSLock()
    private var glingPlayer: AVAudioPlayer?
    private var maxiHitPlayer: AVAudioPlayer?

    private init() {}

    nonisolated static var cacheDirectory: URL {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = caches.appendingPathComponent("PokeVaultSFX", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated func glingWAVURL() -> URL {
        let url = Self.cacheDirectory.appendingPathComponent("pv_gling_v7.wav")
        if !FileManager.default.fileExists(atPath: url.path) {
            let data = Self.buildGlingWAVData()
            try? data.write(to: url, options: .atomic)
        }
        return url
    }

    nonisolated func maxiHitWAVURL() -> URL {
        let url = Self.cacheDirectory.appendingPathComponent("pv_maxi_hit_v7.wav")
        if !FileManager.default.fileExists(atPath: url.path) {
            let data = Self.buildMaxiHitWAVData()
            try? data.write(to: url, options: .atomic)
        }
        return url
    }

    nonisolated func wavURL(for tier: HitAnimationTier) -> URL {
        tier == .maxiHit ? maxiHitWAVURL() : glingWAVURL()
    }

    func playPreview(for tier: HitAnimationTier, volume: Float = 0.85) {
        lock.lock()
        defer { lock.unlock() }

        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)

        let url = wavURL(for: tier)
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            player.volume = min(max(volume, 0), 1)
            player.prepareToPlay()
            player.play()
            if tier == .maxiHit {
                maxiHitPlayer = player
            } else {
                glingPlayer = player
            }
        } catch {
            // Silently ignore preview audio errors
        }
    }

    // MARK: - PCM 16-bit 44.1kHz Mono WAV Generators

    nonisolated static func buildGlingWAVData() -> Data {
        let sampleRate = 44100.0
        let duration = 0.38
        let totalSamples = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            var val = 0.0

            // Note A: F#6 (1480 Hz) crystalline chime
            if t < 0.22 {
                let env = min(t / 0.005, 1.0) * exp(-t * 15.0)
                val += env * (0.55 * sin(2.0 * .pi * 1480.0 * t) + 0.16 * sin(2.0 * .pi * 2960.0 * t))
            }
            // Note B: B6 (1975.5 Hz) sparkle
            let t2 = t - 0.072
            if t2 >= 0 {
                let env2 = min(t2 / 0.005, 1.0) * exp(-t2 * 9.5)
                val += env2 * (0.62 * sin(2.0 * .pi * 1975.5 * t2) + 0.15 * sin(2.0 * .pi * 3951.0 * t2))
            }

            let clamped = max(-0.95, min(0.95, val))
            samples[i] = Int16(clamped * 28000.0)
        }

        return encodeWAV(samples: samples, sampleRate: Int(sampleRate))
    }

    nonisolated static func buildMaxiHitWAVData() -> Data {
        let sampleRate = 44100.0
        let duration = 0.95
        let totalSamples = Int(sampleRate * duration)
        var samples = [Int16](repeating: 0, count: totalSamples)

        let notes: [(start: Double, freq: Double, decay: Double, gain: Double)] = [
            (0.00, 1046.5, 10.0, 0.42), // C6
            (0.075, 1318.5, 9.5, 0.46), // E6
            (0.15, 1568.0, 9.0, 0.50),  // G6
            (0.23, 2093.0, 4.2, 0.62)   // C7 shimmer
        ]

        for i in 0..<totalSamples {
            let t = Double(i) / sampleRate
            var val = 0.0
            for note in notes {
                let dt = t - note.start
                if dt >= 0 {
                    let env = min(dt / 0.006, 1.0) * exp(-dt * note.decay)
                    val += env * note.gain * (
                        sin(2.0 * .pi * note.freq * dt)
                        + 0.22 * sin(2.0 * .pi * note.freq * 2.0 * dt)
                        + 0.08 * sin(2.0 * .pi * note.freq * 3.0 * dt)
                    )
                }
            }
            let clamped = max(-0.95, min(0.95, val))
            samples[i] = Int16(clamped * 28500.0)
        }

        return encodeWAV(samples: samples, sampleRate: Int(sampleRate))
    }

    nonisolated private static func encodeWAV(samples: [Int16], sampleRate: Int) -> Data {
        let numChannels: UInt16 = 1
        let bitsPerSample: UInt16 = 16
        let byteRate = UInt32(sampleRate) * UInt32(numChannels) * UInt32(bitsPerSample / 8)
        let blockAlign = numChannels * (bitsPerSample / 8)
        let dataSize = UInt32(samples.count * MemoryLayout<Int16>.size)
        let chunkSize = 36 + dataSize

        var data = Data(capacity: Int(44 + dataSize))
        data.append(contentsOf: "RIFF".utf8)
        var cs = chunkSize.littleEndian
        data.append(Data(bytes: &cs, count: 4))
        data.append(contentsOf: "WAVE".utf8)

        data.append(contentsOf: "fmt ".utf8)
        var sub1: UInt32 = 16
        sub1 = sub1.littleEndian
        data.append(Data(bytes: &sub1, count: 4))
        var fmt: UInt16 = 1
        fmt = fmt.littleEndian
        data.append(Data(bytes: &fmt, count: 2))
        var ch = numChannels.littleEndian
        data.append(Data(bytes: &ch, count: 2))
        var sr = UInt32(sampleRate).littleEndian
        data.append(Data(bytes: &sr, count: 4))
        var br = byteRate.littleEndian
        data.append(Data(bytes: &br, count: 4))
        var ba = blockAlign.littleEndian
        data.append(Data(bytes: &ba, count: 2))
        var bps = bitsPerSample.littleEndian
        data.append(Data(bytes: &bps, count: 2))

        data.append(contentsOf: "data".utf8)
        var ds = dataSize.littleEndian
        data.append(Data(bytes: &ds, count: 4))

        samples.withUnsafeBufferPointer { ptr in
            if let base = ptr.baseAddress {
                data.append(UnsafeBufferPointer(start: UnsafeRawPointer(base).assumingMemoryBound(to: UInt8.self), count: Int(dataSize)))
            }
        }
        return data
    }
}
