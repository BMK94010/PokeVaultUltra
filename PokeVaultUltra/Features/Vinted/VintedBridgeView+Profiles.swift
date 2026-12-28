import SwiftUI

extension VintedBridgeView {
    var formDefaults: [String: String] {
        ["category": category, "brand": brand, "status": itemCondition, "package_size": packageSize]
    }

    private var profiles: [String: [String: String]] {
        (try? JSONDecoder().decode([String: [String: String]].self, from: profilesData)) ?? [:]
    }

    private func loadChoices(_ values: [String: String]) {
        category = values["category"] ?? ""
        brand = values["brand"] ?? ""
        itemCondition = values["status"] ?? ""
        packageSize = values["package_size"] ?? ""
    }

    @ViewBuilder var profileSettings: some View {
        Section {
            if !profiles.isEmpty {
                Menu("Utiliser un profil") {
                    ForEach(profiles.keys.sorted(), id: \.self) { name in
                        Button(name) {
                            loadChoices(profiles[name] ?? [:])
                            profileNotice = "Profil « \(name) » appliqué."
                        }
                    }
                }.frame(minHeight: KardsMetrics.touch)
            }
            if page == .create || page == .edit {
                Button("Reprendre les choix de cette page") { readChoices() }
                    .frame(minHeight: KardsMetrics.touch).disabled(busy)
            }
            TextField("Catégorie", text: $category)
            TextField("Marque", text: $brand)
            TextField("État commun", text: $itemCondition)
            TextField("Format du colis", text: $packageSize)
            TextField("Nom du nouveau profil", text: $profileName)
            let key = profileName.trimmingCharacters(in: .whitespacesAndNewlines)
            Button("Enregistrer ce profil") {
                var updated = profiles
                updated[key] = formDefaults
                saveProfiles(updated)
                profileName = ""
            }.frame(minHeight: KardsMetrics.touch)
                .disabled(key.isEmpty || profiles[key] != nil || formDefaults.values.allSatisfy { $0.isEmpty })
            if !profiles.isEmpty {
                Menu("Gérer les profils") {
                    ForEach(profiles.keys.sorted(), id: \.self) { name in
                        Button("Supprimer « \(name) »", role: .destructive) {
                            panel = nil
                            confirmation = Confirmation(title: "Supprimer ce profil ?", details: name, button: "Supprimer") {
                                var updated = profiles
                                updated.removeValue(forKey: name)
                                saveProfiles(updated)
                                panel = .settings
                            }
                        }
                    }
                }.frame(minHeight: KardsMetrics.touch)
            }
            if !profileNotice.isEmpty { Text(profileNotice).kardsText(.caption) }
            Button("Vider les valeurs communes") { loadChoices([:]); profileNotice = "" }
                .frame(minHeight: KardsMetrics.touch)
        } header: { Text("Profils de remplissage") } footer: {
            Text("Les valeurs s’appliquent à toutes les fiches. Laisse l’état vide si les cartes diffèrent. Les listes incompatibles restent à choisir sur Vinted.")
        }
    }

    private func saveProfiles(_ values: [String: [String: String]]) {
        do {
            profilesData = try JSONEncoder().encode(values)
            profileNotice = "Profils mis à jour."
        } catch { profileNotice = "Impossible d’enregistrer le profil." }
    }

    private func readChoices() {
        let revision = browser.revision
        busy = true
        Task { @MainActor in
            defer { busy = false }
            do {
                let text = try await browser.perform("readDefaults", revision: revision) as? String ?? "{}"
                let values = try JSONDecoder().decode([String: String].self, from: Data(text.utf8))
                guard !values.isEmpty else { profileNotice = "Aucun choix compatible détecté."; return }
                guard panel == .settings else { return }
                loadChoices(values)
                profileNotice = "\(values.count) choix repris depuis Vinted. Vérifie les valeurs."
            } catch { profileNotice = "Page modifiée. Rouvre les profils." }
        }
    }
}
