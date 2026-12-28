import SwiftUI

/// First launch: first scan, photos and sale. Shown once.
struct KardsOnboardingView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private let steps: [(icon: String, title: String, text: String)] = [
        ("viewfinder", "Ajoute une carte",
         "Ouvre Scan au centre de la barre. Cadre la carte ou cherche son nom dans le catalogue, puis vérifie son état et sa quantité."),
        ("camera.fill", "Prépare tes photos",
         "Dans Studio, choisis Photos Vinted. Prends le devant et le dos, puis associe les deux photos à la fiche."),
        ("tag.fill", "Mets en vente",
         "Dans Stock, touche une carte puis Annonce. Tu confirmes la publication sur Vinted. Retrouve ensuite tes ventes et colis dans Vendre."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                ForEach(steps.indices, id: \.self) { index in
                    let step = steps[index]
                    ScrollView {
                        VStack(spacing: 18) {
                            Image(systemName: step.icon)
                                .font(.system(.largeTitle, weight: .bold))
                                .foregroundStyle(KardsTokens.accent())
                                .accessibilityHidden(true)
                            Text(step.title)
                                .font(.title.bold())
                                .multilineTextAlignment(.center)
                            Text(step.text)
                                .font(.body)
                                .foregroundStyle(KardsTokens.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                        .padding(28)
                    }
                    .defaultScrollAnchor(.center)
                    .accessibilityValue("Étape \(index + 1) sur \(steps.count)")
                    .tag(index)
                }
            }
            .tabViewStyle(.page)

            Button {
                if page < steps.count - 1 {
                    KardsMotion.animate(KardsMotion.quick) { page += 1 }
                } else {
                    finish(openScanner: true)
                }
            } label: {
                Text(page < steps.count - 1 ? "Suivant" : "Scanner ma première carte")
                    .font(.headline)
                    .foregroundStyle(KardsTokens.onAccentColor(for: container.activeWorkspace))
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(KardsTokens.accent(container.activeWorkspace))
            .accessibilityLabel(page < steps.count - 1 ? "Étape suivante" : "Terminer et ouvrir le scanner")
            .padding(.horizontal, 24)

            Button("Passer") { finish(openScanner: false) }
                .frame(minHeight: 44)
                .padding(.bottom, 12)
        }
        .background(KardsBackdrop())
    }

    private func finish(openScanner: Bool) {
        QoLPreferences.defaults.set(true, forKey: KardsLaunchScreens.onboardingKey)
        if openScanner { container.selectedTab = .scanner }
        dismiss()
    }
}

/// « Quoi de neuf » once per app version, after onboarding.
struct KardsWhatsNewView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Version \(KardsLaunchScreens.currentVersion)") {
                    ForEach(KardsLaunchScreens.highlights, id: \.self) { line in
                        Text(line).frame(minHeight: 44, alignment: .leading)
                    }
                }
            }
            .kardsListStyle()
            .navigationTitle("Quoi de neuf")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        QoLPreferences.defaults.set(KardsLaunchScreens.currentVersion, forKey: KardsLaunchScreens.whatsNewKey)
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

enum KardsLaunchScreens {
    static let onboardingKey = "pv.onboarding.done.v1"
    static let whatsNewKey = "pv.whatsNew.lastVersion.v1"
    static var currentVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
    }
    static let highlights = [
        "Stock : touche une carte pour ouvrir sa fiche et préparer ton annonce Vinted.",
        "Vendre : filtre tes colis par étape ou ouvre Bilan pour voir les chiffres du mois.",
        "Studio : retrouve les cartes à photographier et prépare tes vidéos verticales.",
        "Outils : bordereaux, étiquettes, imprimante et scanner sont réunis dans Bordereaux et impression.",
    ]

    static var needsOnboarding: Bool { !QoLPreferences.defaults.bool(forKey: onboardingKey) }
    static var needsWhatsNew: Bool {
        !needsOnboarding && QoLPreferences.defaults.string(forKey: whatsNewKey) != currentVersion
    }
}
