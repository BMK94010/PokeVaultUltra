import SwiftUI

/// First launch: 3 steps (Devin key, first scan, first sale). Shown once.
struct KardsOnboardingView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private let steps: [(icon: String, title: String, text: String)] = [
        ("key.fill", "1. Connecte Devin",
         "Studio → Réglages → Connexion à Devin : colle ta clé. Devin reconnaît tes cartes (nom, série, numéro, cote) à partir des photos."),
        ("viewfinder", "2. Scanne ta première carte",
         "Bouton central Caméra : place la carte dans le cadre, vérifie l'état et la quantité, puis touche Ajouter."),
        ("eurosign.circle.fill", "3. Vends",
         "Onglet Ordres : KARDS prépare l'annonce, les photos, le colis et le bordereau 100×150. Tu gardes toujours le clic final « Publier »."),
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
        "Tes données : une sauvegarde est écrite avant tout remplacement ou vidage, et les imports fusionnent par défaut.",
        "Étiquettes : jusqu'à 20 PDF Vinted d'un coup, découpés en 100×150 et imprimés en série.",
        "Stock : vente rapide en un écran, fusion de doublons sans perte de photo, filtre Tout / Pro / Perso toujours visible.",
        "Caméra : quantité, état et langue mémorisés, recherche hors ligne si la caméra est indisponible.",
    ]

    static var needsOnboarding: Bool { !QoLPreferences.defaults.bool(forKey: onboardingKey) }
    static var needsWhatsNew: Bool {
        !needsOnboarding && QoLPreferences.defaults.string(forKey: whatsNewKey) != currentVersion
    }
}
