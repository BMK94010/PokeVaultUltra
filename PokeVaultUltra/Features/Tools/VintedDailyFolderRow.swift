import SwiftUI

/// Shows where today's Vinted slips are kept and opens that folder in the Files app.
struct VintedDailyFolderRow: View {
    @Environment(\.openURL) private var openURL
    let refreshToken: Int

    private var folder: URL? { VintedDailyArchive.shared.openDay() }
    private var count: Int { VintedDailyArchive.shared.files().count }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            Label("Dossier du jour", systemImage: "folder")
                .font(.subheadline.bold())
                .foregroundStyle(KardsTokens.text)
            Text("Bons et étiquettes du jour : Fichiers > Sur mon iPhone > KARDS > Vinted > \(VintedDailyArchive.folderName(for: Date())).")
                .font(KardsFont.micro)
                .foregroundStyle(KardsTokens.textSecondary)
            Button {
                guard let folder, var parts = URLComponents(url: folder, resolvingAgainstBaseURL: false) else { return }
                parts.scheme = "shareddocuments"
                if let url = parts.url { openURL(url) }
            } label: {
                Text(count == 0 ? "Ouvrir le dossier (vide)" : "Ouvrir le dossier (\(count) PDF)")
                    .font(KardsFont.caption)
                    .frame(minHeight: 44)
            }
            .accessibilityHint("Ouvre le dossier Vinted du jour dans l'app Fichiers")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .kardsCard(padding: 0)
        .id(refreshToken)
    }
}
