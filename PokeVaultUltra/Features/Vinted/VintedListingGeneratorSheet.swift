import SwiftUI

struct VintedListingGeneratorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let item: StockItem

    @State private var titleText: String = ""
    @State private var descriptionText: String = ""
    @State private var copiedBanner: String?

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Titre optimisé") {
                    TextField("Titre", text: $titleText)
                    Button("Copier le titre") {
                        UIPasteboard.general.string = titleText
                        copiedBanner = "Titre copié !"
                        Haptics.notification(.success)
                    }
                }

                Section("Description + Hashtags") {
                    TextEditor(text: $descriptionText)
                        .frame(minHeight: 180)
                    Button("Copier la description") {
                        UIPasteboard.general.string = descriptionText
                        copiedBanner = "Description copiée !"
                        Haptics.notification(.success)
                    }
                }

                if let copiedBanner {
                    Section {
                        Text(copiedBanner).foregroundStyle(KardsTokens.gain)
                    }
                }
            }
                .listRowBackground(KardsTokens.surface)
            }
            .kardsListStyle()
            .navigationTitle("Annonce")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .onAppear {
                titleText = VintedScriptProvider.listingTitle(for: item)
                descriptionText = VintedScriptProvider.listingDescription(for: item)
            }
        }
    }
}
