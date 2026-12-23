import SwiftUI
import UIKit

extension Color {
    init(kardsHex hex: UInt32) {
        self.init(
            red: Double((hex & 0xFF0000) >> 16) / 255,
            green: Double((hex & 0x00FF00) >> 8) / 255,
            blue: Double(hex & 0x0000FF) / 255
        )
    }
}

/// Every color role of one surface. Views ask for a role, never for a raw color.
struct KardsPalette: Equatable {
    let canvas: Color
    let canvasRaised: Color
    let surface: Color
    let surfaceRaised: Color
    let surfaceFloating: Color
    let line: Color
    let lineStrong: Color
    let text: Color
    let textMuted: Color
    let textFaint: Color
    let gain: Color
    let loss: Color
    let warn: Color
    let info: Color
    let accentPro: Color
    let onAccentPro: Color
    let accentPerso: Color
    let onAccentPerso: Color
    let isLight: Bool

    /// Accent of a universe. One value serves as text on a surface and as a fill.
    func accent(_ workspace: WorkspaceScope) -> Color { workspace == .perso ? accentPerso : accentPro }
    /// Text and icons placed on an accent fill.
    func onAccent(_ workspace: WorkspaceScope) -> Color { workspace == .perso ? onAccentPerso : onAccentPro }
}

extension KardsSurfaceTheme {
    /// Contrast of every text / background pair below was computed with the WCAG 2 formula:
    /// text and textMuted >= 4.5:1, textFaint >= 3:1, signals and inks >= 4.5:1, onAccent >= 4.5:1.
    var palette: KardsPalette {
        switch self {
        case .obsidianPro:
            return KardsPalette(
                canvas: Color(kardsHex: 0x050609), canvasRaised: Color(kardsHex: 0x0A0C12),
                surface: Color(kardsHex: 0x10131C), surfaceRaised: Color(kardsHex: 0x171C28),
                surfaceFloating: Color(kardsHex: 0x1C2130),
                line: Color.white.opacity(0.09), lineStrong: Color.white.opacity(0.18),
                text: Color(kardsHex: 0xF7F8FA), textMuted: Color(kardsHex: 0x9BA2B2), textFaint: Color(kardsHex: 0x676E7E),
                gain: Color(kardsHex: 0x2CE080), loss: Color(kardsHex: 0xFF5A65),
                warn: Color(kardsHex: 0xF5AD32), info: Color(kardsHex: 0x5BA8FF),
                accentPro: Color(kardsHex: 0x6B93FF), onAccentPro: Color(kardsHex: 0x06080D),
                accentPerso: Color(kardsHex: 0xE5C16E), onAccentPerso: Color(kardsHex: 0x12100B),
                isLight: false
            )
        case .titaneBrut:
            return KardsPalette(
                canvas: Color(kardsHex: 0x0F1012), canvasRaised: Color(kardsHex: 0x151719),
                surface: Color(kardsHex: 0x1B1D21), surfaceRaised: Color(kardsHex: 0x25282D),
                surfaceFloating: Color(kardsHex: 0x303439),
                line: Color.white.opacity(0.08), lineStrong: Color.white.opacity(0.18),
                text: Color(kardsHex: 0xF2F2F0), textMuted: Color(kardsHex: 0xA6A8AA), textFaint: Color(kardsHex: 0x7C7F82),
                gain: Color(kardsHex: 0x3BD98A), loss: Color(kardsHex: 0xFF6B6B),
                warn: Color(kardsHex: 0xF2B03D), info: Color(kardsHex: 0x7DB8F2),
                accentPro: Color(kardsHex: 0xE8E4DA), onAccentPro: Color(kardsHex: 0x0F1012),
                accentPerso: Color(kardsHex: 0xD8B46A), onAccentPerso: Color(kardsHex: 0x0F1012),
                isLight: false
            )
        case .papierMineral:
            return KardsPalette(
                canvas: Color(kardsHex: 0xF4F2EE), canvasRaised: Color(kardsHex: 0xECE9E3),
                surface: .white, surfaceRaised: Color(kardsHex: 0xF8F6F2), surfaceFloating: .white,
                line: Color.black.opacity(0.08), lineStrong: Color.black.opacity(0.16),
                text: Color(kardsHex: 0x14161A), textMuted: Color(kardsHex: 0x5A5E66), textFaint: Color(kardsHex: 0x7E828A),
                gain: Color(kardsHex: 0x0B7A3C), loss: Color(kardsHex: 0xC92A2A),
                warn: Color(kardsHex: 0x9C5200), info: Color(kardsHex: 0x1B63BE),
                accentPro: Color(kardsHex: 0x1B56CC), onAccentPro: .white,
                accentPerso: Color(kardsHex: 0x7D5512), onAccentPerso: .white,
                isLight: true
            )
        case .holoMidnight:
            return KardsPalette(
                canvas: Color(kardsHex: 0x07061A), canvasRaised: Color(kardsHex: 0x0D0B26),
                surface: Color(kardsHex: 0x141033), surfaceRaised: Color(kardsHex: 0x1D1848),
                surfaceFloating: Color(kardsHex: 0x28215E),
                line: Color.white.opacity(0.10), lineStrong: Color.white.opacity(0.20),
                text: Color(kardsHex: 0xF4F2FF), textMuted: Color(kardsHex: 0xABA6D0), textFaint: Color(kardsHex: 0x7B76A6),
                gain: Color(kardsHex: 0x3BE38F), loss: Color(kardsHex: 0xFF6584),
                warn: Color(kardsHex: 0xFFB84D), info: Color(kardsHex: 0x7FA8FF),
                accentPro: Color(kardsHex: 0xA79CFF), onAccentPro: Color(kardsHex: 0x0D0B26),
                accentPerso: Color(kardsHex: 0xF0C36B), onAccentPerso: Color(kardsHex: 0x14161A),
                isLight: false
            )
        }
    }

    var label: String {
        switch self {
        case .obsidianPro: return "Obsidian"
        case .titaneBrut: return "Titane"
        case .papierMineral: return "Papier"
        case .holoMidnight: return "Minuit"
        }
    }
}

struct KardsPaletteKey: EnvironmentKey {
    static var defaultValue: KardsPalette { KardsTokens.palette }
}

extension EnvironmentValues {
    var kards: KardsPalette {
        get { self[KardsPaletteKey.self] }
        set { self[KardsPaletteKey.self] = newValue }
    }
}
