import SwiftUI
import AudioToolbox
import CoreMotion

// MARK: - KARDS Design System (Minimalist Brutalist · Mineral Ceramic · 120 Hz)

enum KardsSurfaceTheme: String, CaseIterable, Identifiable {
    case obsidianPro = "Obsidian Pro"
    case titaneBrut = "Titane Brut"
    case papierMineral = "Papier Minéral"
    case holoMidnight = "Holo Midnight"

    var id: String { rawValue }

    var isLight: Bool { self == .papierMineral }

    var canvas: Color {
        switch self {
        case .obsidianPro:   return Color(red: 0.012, green: 0.016, blue: 0.024) // #030406 OLED Pure
        case .titaneBrut:    return Color(red: 0.055, green: 0.059, blue: 0.067) // #0E0F11 Titanium
        case .papierMineral: return Color(red: 0.965, green: 0.969, blue: 0.976) // #F6F7F9 Daylight Brocante
        case .holoMidnight:  return Color(red: 0.024, green: 0.020, blue: 0.059) // #06050F Deep Holo
        }
    }

    var surface: Color {
        switch self {
        case .obsidianPro:   return Color(red: 0.043, green: 0.051, blue: 0.071) // #0B0D12 Ceramic Matte
        case .titaneBrut:    return Color(red: 0.094, green: 0.100, blue: 0.114)
        case .papierMineral: return Color.white
        case .holoMidnight:  return Color(red: 0.059, green: 0.051, blue: 0.125)
        }
    }

    var surfaceElevated: Color {
        switch self {
        case .obsidianPro:   return Color(red: 0.078, green: 0.090, blue: 0.122)
        case .titaneBrut:    return Color(red: 0.135, green: 0.142, blue: 0.160)
        case .papierMineral: return Color(red: 0.933, green: 0.941, blue: 0.953)
        case .holoMidnight:  return Color(red: 0.095, green: 0.082, blue: 0.188)
        }
    }

    var textPrimary: Color {
        isLight ? Color(red: 0.043, green: 0.051, blue: 0.071) : Color.white.opacity(0.96)
    }

    var textSecondary: Color {
        isLight ? Color(red: 0.34, green: 0.37, blue: 0.43) : Color.white.opacity(0.58)
    }

    var hairline: Color {
        isLight ? Color.black.opacity(0.09) : Color.white.opacity(0.09)
    }

    var zenithalHighlight: Color {
        isLight ? Color.white.opacity(0.85) : Color.white.opacity(0.18)
    }

    func accent(for workspace: WorkspaceScope) -> Color {
        switch workspace {
        case .perso:
            return isLight ? Color(red: 0.02, green: 0.56, blue: 0.40) : Color(red: 0.063, green: 0.80, blue: 0.56)
        case .pro, .all:
            switch self {
            case .titaneBrut: return Color(red: 0.89, green: 0.77, blue: 0.48) // Champagne Gold
            case .holoMidnight: return Color(red: 0.54, green: 0.44, blue: 0.98) // Prism Violet
            default: return isLight ? Color(red: 0.11, green: 0.36, blue: 0.92) : Color(red: 0.25, green: 0.54, blue: 0.99)
            }
        }
    }

    var icon: String {
        switch self {
        case .obsidianPro:   return "moon.stars.fill"
        case .titaneBrut:    return "cube.fill"
        case .papierMineral: return "sun.max.fill"
        case .holoMidnight:  return "sparkles"
        }
    }

    var preferredScheme: ColorScheme {
        isLight ? .light : .dark
    }
}

enum KardsFocusMode: String, CaseIterable, Identifiable {
    case all = "Complet"
    case business = "Business"
    case filming = "Tournage"
    case brocante = "Brocante"
    case collection = "Collection"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .all:        return "square.grid.2x2"
        case .business:   return "briefcase.fill"
        case .filming:    return "video.fill"
        case .brocante:   return "tag.fill"
        case .collection: return "sparkles.rectangle.stack.fill"
        }
    }
}

// MARK: - Unified 120 Hz Spring Choreography & 5 Signature Haptics + ASMR Sound

enum KardsMotion {
    static let snappy  = Animation.spring(response: 0.26, dampingFraction: 0.82)
    static let spatial = Animation.spring(response: 0.42, dampingFraction: 0.86)
    static let silky   = Animation.spring(response: 0.58, dampingFraction: 0.90)
}

enum KardsSoundHaptics {
    static var soundEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "kards.soundEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "kards.soundEnabled") }
    }

    @MainActor static func curveTick() {
        Haptics.selection()
    }

    @MainActor static func scannerLock() {
        Haptics.impact(.rigid)
        if soundEnabled { AudioServicesPlaySystemSound(1104) }
    }

    @MainActor static func saleDouble() {
        Haptics.impact(.medium)
        Task {
            try? await Task.sleep(for: .milliseconds(90))
            Haptics.notification(.success)
        }
        if soundEnabled { AudioServicesPlaySystemSound(1057) }
    }

    @MainActor static func bigHitCrescendo() {
        Haptics.impact(.light)
        Task {
            try? await Task.sleep(for: .milliseconds(70))
            Haptics.impact(.medium)
            try? await Task.sleep(for: .milliseconds(70))
            Haptics.notification(.success)
        }
        if soundEnabled { AudioServicesPlaySystemSound(1025) }
    }

    @MainActor static func softWarn() {
        Haptics.notification(.warning)
    }
}

// MARK: - KARDS Geometric Monogram & < 0.6s Cinematic Boot Overlay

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
            withAnimation(.easeOut(duration: 0.34)) {
                sweepOffset = 140
                scale = 1.0
            }
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(.easeOut(duration: 0.18)) {
                opacity = 0
            }
            try? await Task.sleep(for: .milliseconds(190))
            onFinished()
        }
    }
}

// MARK: - Mineral Ceramic Card Modifier (Zenithal 0.5px Rim + Concentric Radius)

struct KardsMineralCardModifier: ViewModifier {
    let theme: KardsSurfaceTheme
    var radius: CGFloat = 20
    var padding: CGFloat = 16
    var borderTint: Color? = nil

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(theme.surface, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                borderTint?.opacity(0.55) ?? theme.zenithalHighlight,
                                borderTint?.opacity(0.18) ?? theme.hairline,
                                .clear
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.8
                    )
            )
            .shadow(color: theme.isLight ? Color.black.opacity(0.05) : .clear, radius: 10, y: 4)
    }
}

extension View {
    func kardsCard(theme: KardsSurfaceTheme, radius: CGFloat = 20, padding: CGFloat = 16, borderTint: Color? = nil) -> some View {
        modifier(KardsMineralCardModifier(theme: theme, radius: radius, padding: padding, borderTint: borderTint))
    }
}

// MARK: - Optical Fading Hairline & Sculpted Micro-LED Pill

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
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

// MARK: - Floating Global Undo 5s Toast Pill & In-App Dynamic Island Activity Pill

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
                .lineLimit(1)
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
