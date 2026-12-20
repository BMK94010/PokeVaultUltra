import SwiftUI
import PhotosUI
import UIKit

extension SocialCopilotToolDetailView {
    // 10. Bilan Hebdo Croissance
    var weeklyReviewContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardBox {
                Text("Saisis tes chiffres du dimanche soir (10 s) :").font(.footnote).foregroundStyle(.secondary)
                HStack {
                    TextField("Posts TikTok", text: $wkTikTokPosts).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    TextField("Vues TikTok", text: $wkTikTokViews).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                }
                HStack {
                    TextField("Posts Shorts", text: $wkShortsPosts).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    TextField("Vues Shorts", text: $wkShortsViews).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                }
                HStack {
                    TextField("+Abonnés", text: $wkNewSubs).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                    TextField("Visites pokepoka", text: $wkShopVisits).textFieldStyle(.roundedBorder).keyboardType(.numberPad)
                }
                Button("Enregistrer le bilan de la semaine") {
                    suiteStore.addWeeklyReport(WeeklySocialReportEntry(
                        tiktokPosts: Int(wkTikTokPosts) ?? 0,
                        tiktokViews: Int(wkTikTokViews) ?? 0,
                        shortsPosts: Int(wkShortsPosts) ?? 0,
                        shortsViews: Int(wkShortsViews) ?? 0,
                        newFollowers: Int(wkNewSubs) ?? 0,
                        shopVisits: Int(wkShopVisits) ?? 0
                    ))
                    Haptics.notification(.success)
                    showToast("Bilan hebdo enregistré !")
                }
                .font(.footnote.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(KardsTokens.accent(), in: RoundedRectangle(cornerRadius: KardsMetrics.rS))
                .foregroundStyle(KardsTokens.onAccent)
            }
            ForEach(suiteStore.weeklyReports) { rep in
                cardBox {
                    Text(rep.date.formatted(date: .abbreviated, time: .omitted))
                        .font(.footnote.bold()).foregroundStyle(KardsTokens.accent())
                    Text("TikTok : \(rep.tiktokPosts) posts · \(rep.tiktokViews) vues  |  Shorts : \(rep.shortsPosts) posts · \(rep.shortsViews) vues")
                        .font(.footnote)
                    Text("+\(rep.newFollowers) abonnés · \(rep.shopVisits) visites pokepoka.com")
                        .font(.footnote.bold()).foregroundStyle(KardsTokens.gain)
                }
            }
        }
    }

    // Helpers
    func cardBox<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
    }

    func copyableRow(badge: String, text: String) -> some View {
        Button {
            UIPasteboard.general.string = text
            Haptics.notification(.success)
            showToast("Copié dans le presse-papiers !")
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(badge)
                        .kardsFont(10, weight: .black)
                        .foregroundStyle(KardsTokens.accent())
                    Spacer()
                    Image(systemName: "doc.on.doc")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Text(text)
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(KardsTokens.surface, in: RoundedRectangle(cornerRadius: KardsMetrics.rM))
        }
        .buttonStyle(.plain)
    }

    func showToast(_ msg: String) {
        KardsMotion.animate { toastMsg = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            KardsMotion.animate { if toastMsg == msg { toastMsg = nil } }
        }
    }
}
