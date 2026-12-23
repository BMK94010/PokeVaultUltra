import SwiftUI
import AudioToolbox

enum KardsSurfaceTheme: String, CaseIterable, Identifiable {
    case obsidianPro = "Obsidian Pro"
    case titaneBrut = "Titane Brut"
    case papierMineral = "Papier Minéral"
    case holoMidnight = "Holo Midnight"

    var id: String { rawValue }
    var isLight: Bool { self == .papierMineral }

    var canvas: Color { palette.canvas }
    var surface: Color { palette.surface }
    var surfaceElevated: Color { palette.surfaceRaised }
    var textPrimary: Color { palette.text }
    var textSecondary: Color { palette.textMuted }
    var hairline: Color { palette.line }

    var zenithalHighlight: Color {
        isLight ? Color.white.opacity(0.85) : Color.white.opacity(0.14)
    }

    func accent(for workspace: WorkspaceScope) -> Color { palette.accent(workspace) }

    var icon: String {
        switch self {
        case .obsidianPro:   return "moon.stars.fill"
        case .titaneBrut:    return "cube.fill"
        case .papierMineral: return "sun.max.fill"
        case .holoMidnight:  return "sparkles"
        }
    }

    var preferredScheme: ColorScheme { isLight ? .light : .dark }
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

enum KardsSoundHaptics {
    static var soundEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: "kards.soundEnabled") }
        set { UserDefaults.standard.set(newValue, forKey: "kards.soundEnabled") }
    }

    @MainActor static func curveTick() { Haptics.selection() }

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

    @MainActor static func softWarn() { Haptics.notification(.warning) }
}
