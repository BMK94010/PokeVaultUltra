import SwiftUI

struct KardsMonogram: View {
    var size: CGFloat = 24
    var accent: Color = .white

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [accent, accent.opacity(0.35), .white.opacity(0.7)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1.4, size * 0.08)
                )
            Path { p in
                let w = size
                let h = size
                p.move(to: CGPoint(x: w * 0.30, y: h * 0.24))
                p.addLine(to: CGPoint(x: w * 0.30, y: h * 0.76))
                p.move(to: CGPoint(x: w * 0.72, y: h * 0.24))
                p.addLine(to: CGPoint(x: w * 0.34, y: h * 0.50))
                p.addLine(to: CGPoint(x: w * 0.72, y: h * 0.76))
            }
            .stroke(accent, style: StrokeStyle(lineWidth: max(1.8, size * 0.095), lineCap: .square, lineJoin: .miter))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct KardsCinematicSplashOverlay: View {
    let theme: KardsSurfaceTheme
    let accent: Color
    var onFinished: () -> Void

    @State private var sweepOffset: CGFloat = -140
    @State private var scale: CGFloat = 0.88
    @State private var opacity: Double = 1.0

    var body: some View {
        ZStack {
            theme.canvas.ignoresSafeArea()
            VStack(spacing: 14) {
                ZStack {
                    KardsMonogram(size: 62, accent: accent)
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [.clear, .white.opacity(0.55), .clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: 44, height: 80)
                        .rotationEffect(.degrees(24))
                        .offset(x: sweepOffset)
                        .mask(KardsMonogram(size: 62, accent: .white))
                }
                .scaleEffect(scale)

                Text("KARDS")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .tracking(8)
                    .foregroundStyle(theme.textPrimary)
            }
        }
        .opacity(opacity)
        .allowsHitTesting(false)
        .task {
            Haptics.impact(.light)
            KardsMotion.animate(.easeOut(duration: 0.34)) {
                sweepOffset = 140
                scale = 1.0
            }
            try? await Task.sleep(for: .milliseconds(380))
            KardsMotion.animate(.easeOut(duration: 0.18)) {
                opacity = 0
            }
            try? await Task.sleep(for: .milliseconds(190))
            onFinished()
        }
    }
}

struct KardsOpticalDivider: View {
    let theme: KardsSurfaceTheme

    var body: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [.clear, theme.hairline.opacity(1.5), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(height: 1)
    }
}

struct KardsMicroLEDPill: View {
    let label: String
    let color: Color
    let theme: KardsSurfaceTheme
    var pulsing: Bool = false
    @State private var pulse = false

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                if pulsing {
                    Circle()
                        .fill(color.opacity(0.35))
                        .frame(width: 11, height: 11)
                        .scaleEffect(pulse ? 1.35 : 0.8)
                        .opacity(pulse ? 0.15 : 0.7)
                }
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
            }
            Text(label)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(theme.textPrimary)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(theme.surfaceElevated, in: Capsule())
        .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.7))
        .onAppear {
            guard pulsing else { return }
            KardsMotion.animate(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

struct KardsUndoToastPill: View {
    let message: String
    let theme: KardsSurfaceTheme
    let accent: Color
    var onUndo: (() -> Void)?
    var onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(accent)
            Text(message)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(theme.textPrimary)
                .lineLimit(2)
            if let onUndo {
                Button("Annuler") {
                    Haptics.impact(.light)
                    onUndo()
                    onDismiss()
                }
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(accent.opacity(0.15), in: Capsule())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: Capsule())
        .background(theme.surface.opacity(0.85), in: Capsule())
        .overlay(Capsule().strokeBorder(theme.hairline, lineWidth: 0.8))
        .shadow(color: .black.opacity(0.28), radius: 14, y: 6)
        .accessibilityElement(children: .combine)
    }
}

struct KardsActivityIslandPill: View {
    let text: String
    let accent: Color

    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .tint(accent)
                .scaleEffect(0.75)
            Text(text)
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.92), in: Capsule())
        .overlay(Capsule().strokeBorder(accent.opacity(0.45), lineWidth: 0.8))
        .shadow(color: accent.opacity(0.25), radius: 10, y: 4)
    }
}
