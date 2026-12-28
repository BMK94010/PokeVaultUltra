import SwiftUI

extension KardsSurfaceTheme {
    /// Liquid-glass palettes. Surfaces are the opaque equivalent of the glass over the canvas, so a fill that
    /// must hide what is behind it still does. Text contrast was computed with the WCAG 2 formula on the
    /// brightest backdrop (lights and glass included): text and textMuted ≥ 4.5:1, signals ≥ 4.5:1.
    var glassPalette: KardsPalette {
        switch self {
        case .givre:
            return KardsPalette(
                canvas: Color(kardsHex: 0xEEF2F8), canvasRaised: Color(kardsHex: 0xDDE6F2),
                surface: Color(kardsHex: 0xF7F9FC), surfaceRaised: Color(kardsHex: 0xEDF1F7), surfaceFloating: .white,
                line: Color.black.opacity(0.08), lineStrong: Color.black.opacity(0.16),
                text: Color(kardsHex: 0x0B1220), textMuted: Color(kardsHex: 0x39445A), textFaint: Color(kardsHex: 0x5C6880),
                gain: Color(kardsHex: 0x0B5C3A), loss: Color(kardsHex: 0x962222),
                warn: Color(kardsHex: 0x7A4300), info: Color(kardsHex: 0x0A55C8),
                accentPro: Color(kardsHex: 0x0A55C8), onAccentPro: .white,
                accentPerso: Color(kardsHex: 0x6A3FC0), onAccentPerso: .white,
                isLight: true, isGlass: true,
                lights: [Color(kardsHex: 0xB5CEFF), Color(kardsHex: 0xDCC8FF), Color(kardsHex: 0xBDEEDF)]
            )
        case .onyx:
            return KardsPalette(
                canvas: Color(kardsHex: 0x050506), canvasRaised: Color(kardsHex: 0x101114),
                surface: Color(kardsHex: 0x212224), surfaceRaised: Color(kardsHex: 0x313234),
                surfaceFloating: Color(kardsHex: 0x3A3B3E),
                line: Color.white.opacity(0.10), lineStrong: Color.white.opacity(0.20),
                text: Color(kardsHex: 0xF5F5F7), textMuted: Color(kardsHex: 0xC2C4CC), textFaint: Color(kardsHex: 0x9A9CA6),
                gain: Color(kardsHex: 0x8FDDB0), loss: Color(kardsHex: 0xFFA49A),
                warn: Color(kardsHex: 0xFFD27A), info: Color(kardsHex: 0xA9D4FF),
                accentPro: Color(kardsHex: 0xEDEDF2), onAccentPro: Color(kardsHex: 0x0A0A0C),
                accentPerso: Color(kardsHex: 0xE5C89A), onAccentPerso: Color(kardsHex: 0x14100A),
                isLight: false, isGlass: true,
                lights: [Color(kardsHex: 0x2A2D3A), Color(kardsHex: 0x3A3020), Color(kardsHex: 0x1C2B3C)]
            )
        default:
            return KardsPalette(
                canvas: Color(kardsHex: 0x070B1A), canvasRaised: Color(kardsHex: 0x0E1330),
                surface: Color(kardsHex: 0x212641), surfaceRaised: Color(kardsHex: 0x32364F),
                surfaceFloating: Color(kardsHex: 0x3A3F58),
                line: Color.white.opacity(0.10), lineStrong: Color.white.opacity(0.20),
                text: Color(kardsHex: 0xF5F7FF), textMuted: Color(kardsHex: 0xC3C9E0), textFaint: Color(kardsHex: 0x9AA2C0),
                gain: Color(kardsHex: 0x8BE6B8), loss: Color(kardsHex: 0xFFB8B0),
                warn: Color(kardsHex: 0xFFD27A), info: Color(kardsHex: 0x8FD3FF),
                accentPro: Color(kardsHex: 0x8FD3FF), onAccentPro: Color(kardsHex: 0x04121F),
                accentPerso: Color(kardsHex: 0xD3C6FF), onAccentPerso: Color(kardsHex: 0x120B2A),
                isLight: false, isGlass: true,
                lights: [Color(kardsHex: 0x3B2A8C), Color(kardsHex: 0x0A4254), Color(kardsHex: 0x6A1F6B)]
            )
        }
    }
}

/// Soft coloured lights behind the glass. Static, so it costs nothing while scrolling.
struct KardsGlassLights: View {
    @Environment(\.kards) private var k
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @Environment(\.colorSchemeContrast) private var contrast

    /// Drawn in screen coordinates, so a backdrop nested in a smaller area lines up with the one behind it.
    var body: some View {
        GeometryReader { geo in
            let screen = UIScreen.main.bounds.size
            let origin = geo.frame(in: .global).origin
            let side = min(screen.width, screen.height)
            ZStack {
                LinearGradient(colors: [k.canvas, k.canvasRaised], startPoint: .top, endPoint: .bottom)
                if !reduceTransparency, contrast != .increased, k.lights.count >= 3 {
                    light(k.lights[0], side * 0.9).position(x: screen.width * 0.15, y: screen.height * 0.12)
                    light(k.lights[1], side * 1.0).position(x: screen.width * 0.95, y: screen.height * 0.45)
                    light(k.lights[2], side * 0.9).position(x: screen.width * 0.2, y: screen.height * 0.88)
                }
            }
            .frame(width: screen.width, height: screen.height)
            .offset(x: -origin.x, y: -origin.y)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func light(_ color: Color, _ size: CGFloat) -> some View {
        RadialGradient(colors: [color.opacity(k.isLight ? 0.68 : 0.54), .clear],
                       center: .center, startRadius: 0, endRadius: size)
            .frame(width: size * 2, height: size * 2)
    }
}

/// Glass fill of a card: system blur, a light veil, and a rim that is bright at the top like a lens edge.
struct KardsGlassFill<S: InsettableShape>: View {
    let shape: S
    var raised = false
    @Environment(\.kards) private var k

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial).environment(\.colorScheme, k.isLight ? .light : .dark)
            shape.fill(LinearGradient(colors: [k.surfaceRaised.opacity(raised ? 0.82 : 0.66), k.surface.opacity(0.62)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.strokeBorder(
                LinearGradient(
                    colors: [Color.white.opacity(k.isLight ? 0.95 : 0.34), k.line, k.lineStrong],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        }
    }
}

/// Background of a `List`/`Form` row: glass in the glass themes, opaque when the user asks for less transparency.
struct KardsListRowBackground: View {
    @Environment(\.kards) private var k
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        if k.isGlass && !reduceTransparency && contrast != .increased {
            ZStack {
                Rectangle().fill(.ultraThinMaterial).environment(\.colorScheme, k.isLight ? .light : .dark)
                Rectangle().fill(k.surface.opacity(0.65))
            }
        } else {
            k.surface
        }
    }
}
