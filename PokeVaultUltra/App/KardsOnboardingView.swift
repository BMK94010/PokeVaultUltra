import SwiftUI

/// First launch: 3 steps (Devin key, first scan, first sale). Shown once.
struct KardsOnboardingView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private let steps: [(icon: String, title: String, text: String)] = [
        ("key.fill", "1. Connecte Devin",
         "Réglages → Connexion Devin : colle ta clé apk_user_… Devin est la seule IA de KARDS et ne fait que la recherche (nom, série, numéro, cote)."),
        ("viewfinder", "2. Scanne ta première carte",
         "Onglet Scan : tiens la carte dans le cadre. Elle s'ajoute seule au stock. Le bouton « File Devin » envoie les photos une par une."),
        ("eurosign.circle.fill", "3. Vends",
         "Onglet Vendre : KARDS prépare l'annonce Vinted et les photos. Tu gardes toujours le clic final « Publier »."),
    ]

    var body: some View {
        VStack(spacing: 24) {
            TabView(selection: $page) {
                ForEach(steps.indices, id: \.self) { index in
                    let step = steps[index]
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
                    .tag(index)
                }
            }
            .tabViewStyle(.page)

            Button {
                if page < steps.count - 1 {
                    withAnimation { page += 1 }
                } else {
                    finish(openScanner: true)
                }
            } label: {
                Text(page < steps.count - 1 ? "Suivant" : "Scanner ma première carte")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .accessibilityLabel(page < steps.count - 1 ? "Étape suivante" : "Terminer et ouvrir le scanner")
            .padding(.horizontal, 24)

            Button("Passer") { finish(openScanner: false) }
                .frame(minHeight: 44)
                .padding(.bottom, 12)
        }
        .background(KardsTokens.canvas.ignoresSafeArea())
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
        "Devin : point d'état, file /queue qui survit à la fermeture, hors-ligne, 50 dernières réponses.",
        "Scanner : bouton Rescanner, torche auto, zoom mémorisé, vibration forte pour les cartes chères.",
        "Collection : export / import CSV, lot conseillé, mode présentation, badge photo manquante.",
        "Fiscalité : PDF annuel, alerte DAC7, objectif du mois et rappel URSSAF.",
    ]

    static var needsOnboarding: Bool { !QoLPreferences.defaults.bool(forKey: onboardingKey) }
    static var needsWhatsNew: Bool {
        !needsOnboarding && QoLPreferences.defaults.string(forKey: whatsNewKey) != currentVersion
    }
}
