import SwiftUI
import SwiftData
import LocalAuthentication

// 3. System, Surfaces & Commercial Controls (4 Surfaces, Left-Handed, Sound ASMR, Face ID Pro)
struct KardsSystemStudioControlView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var soundOn: Bool = KardsSoundHaptics.soundEnabled
    @State private var faceIDStatus: String = "Prêt"

    var body: some View {
        @Bindable var c = container
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // 4 Adaptive Surfaces
                        VStack(alignment: .leading, spacing: 12) {
                            Text("SURFACE & AMBIANCE KARDS")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .tracking(1.4)
                                .foregroundStyle(accent)

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                ForEach(KardsSurfaceTheme.allCases) { s in
                                    let selected = container.surfaceTheme == s
                                    Button {
                                        KardsMotion.animate(KardsMotion.spatial) {
                                            container.surfaceTheme = s
                                        }
                                        Haptics.selection()
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: s.icon)
                                                .foregroundStyle(selected ? KardsTokens.onAccent : accent)
                                            Text(s.rawValue)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(selected ? KardsTokens.onAccent : theme.textPrimary)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(12)
                                        .background(selected ? accent : theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Focus Mode
                        VStack(alignment: .leading, spacing: 10) {
                            Text("FOCUS MODE ACTIF")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(theme.textSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(KardsFocusMode.allCases) { mode in
                                        let active = container.focusMode == mode
                                        Button {
                                            KardsMotion.animate(KardsMotion.snappy) { container.focusMode = mode }
                                            Haptics.selection()
                                        } label: {
                                            Label(mode.rawValue, systemImage: mode.icon)
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(active ? accent : theme.surfaceElevated, in: Capsule())
                                                .foregroundStyle(active ? KardsTokens.onAccent : theme.textPrimary)
                                        }
                                    }
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Ergonomie & Sécurité Pro
                        VStack(spacing: 14) {
                            Toggle("Mode Gaucher (contrôles inversés)", isOn: $c.leftHandedMode)
                                .tint(accent)
                            KardsOpticalDivider(theme: theme)
                            Toggle("Signature Sonore ASMR", isOn: $soundOn)
                                .tint(accent)
                                .onChange(of: soundOn) { _, val in
                                    KardsSoundHaptics.soundEnabled = val
                                    if val { KardsSoundHaptics.scannerLock() }
                                }
                            KardsOpticalDivider(theme: theme)
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Verrouillage Face ID Espace Pro")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(theme.textPrimary)
                                    Text(faceIDStatus)
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                                Button("Tester") {
                                    let ctx = LAContext()
                                    var err: NSError?
                                    if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
                                        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Déverrouiller l'espace KARDS Pro") { ok, _ in
                                            DispatchQueue.main.async {
                                                faceIDStatus = ok ? "Vérifié ✓" : "Refusé"
                                            }
                                        }
                                    } else {
                                        faceIDStatus = "Biométrie indisponible"
                                    }
                                }
                                .font(.caption.bold())
                                .buttonStyle(KardsQuietStyle())
                            }
                        }
                        .foregroundStyle(theme.textPrimary)
                        .kardsCard(theme: theme)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Apparence")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
