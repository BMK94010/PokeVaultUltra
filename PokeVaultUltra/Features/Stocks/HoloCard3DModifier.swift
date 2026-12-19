import SwiftUI
import CoreMotion

// MARK: - 3D Gyroscope Holographic Sheen & Pinch-to-Zoom Grid Math (Idea #6 · v8.0)

@MainActor
final class HoloTiltMotionManager: ObservableObject {
    static let shared = HoloTiltMotionManager()

    @Published var pitch: Double = 0.0
    @Published var roll: Double = 0.0

    private let motion = CMMotionManager()
    private var activeConsumers: Int = 0

    private init() {}

    func attach() {
        activeConsumers += 1
        guard activeConsumers == 1, motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 30.0 // 30 Hz smooth, 0% thermal impact
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let att = data?.attitude else { return }
            self?.pitch = max(-0.45, min(0.45, att.pitch))
            self?.roll = max(-0.45, min(0.45, att.roll))
        }
    }

    func detach() {
        activeConsumers = max(0, activeConsumers - 1)
        if activeConsumers == 0, motion.isDeviceMotionActive {
            motion.stopDeviceMotionUpdates()
        }
    }
}

struct HoloCard3DModifier: ViewModifier {
    let enabled: Bool
    @ObservedObject private var tilt = HoloTiltMotionManager.shared

    func body(content: Content) -> some View {
        if enabled {
            content
                .overlay(
                    LinearGradient(
                        colors: [
                            Color.clear,
                            Color.white.opacity(0.18),
                            Color(red: 0.96, green: 0.72, blue: 0.23).opacity(0.14),
                            Color.clear
                        ],
                        startPoint: UnitPoint(x: 0.5 + tilt.roll, y: 0.0),
                        endPoint: UnitPoint(x: 0.5 - tilt.roll, y: 1.0)
                    )
                    .allowsHitTesting(false)
                )
                .rotation3DEffect(.degrees(tilt.roll * 10), axis: (x: 0, y: 1, z: 0))
                .rotation3DEffect(.degrees(-tilt.pitch * 8), axis: (x: 1, y: 0, z: 0))
                .onAppear { tilt.attach() }
                .onDisappear { tilt.detach() }
        } else {
            content
        }
    }
}

extension View {
    func pvHoloCard3D(enabled: Bool) -> some View {
        modifier(HoloCard3DModifier(enabled: enabled))
    }
}

enum PinchZoomColumnMath {
    nonisolated static func nextColumnCount(current: Int, magnification: CGFloat) -> Int {
        if magnification > 1.18 {
            return max(1, current - 1) // Zoom in -> fewer, larger columns
        } else if magnification < 0.84 {
            return min(4, current + 1) // Zoom out -> more, denser columns
        }
        return min(max(current, 1), 4)
    }
}
