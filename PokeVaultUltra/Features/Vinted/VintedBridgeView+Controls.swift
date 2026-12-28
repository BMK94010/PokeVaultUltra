import SwiftUI
import WebKit

extension VintedBridgeView {
    var controls: some View {
        HStack(spacing: KardsMetrics.s1) {
            if browser.canGoBack {
                KardsIconButton("chevron.left", label: "Page précédente") { browser.webView.goBack() }
            }
            if page == .create && selection == nil {
                Spacer()
            } else {
                stockPicker.kardsFlat()
            }
            if platform == .cardmarket, let selection {
                KardsButton("Remplir", compact: true) { fillMarket(selection) }
            } else if platform == .vinted, let selection {
                pageAction(selection).kardsFlat()
            } else if browser.canGoForward {
                KardsIconButton("chevron.right", label: "Page suivante") { browser.webView.goForward() }
            }
        }
        .disabled(busy || browser.loading)
        .padding(.horizontal, KardsMetrics.s2)
        .padding(.vertical, KardsMetrics.s1)
    }

    private var stockPicker: some View {
        Button { handle("pick") } label: {
            HStack(spacing: KardsMetrics.s2) {
                if !typeSize.isAccessibilitySize {
                    Image(systemName: "rectangle.stack").foregroundStyle(ink).accessibilityHidden(true)
                }
                VStack(alignment: .leading) {
                    Text(selection?.name ?? "Choisir une fiche").font(.subheadline.weight(.semibold)).lineLimit(2)
                    if let selection {
                        Text(inSeries ? "\(pending.count) à traiter" : selection.resolvedSKU)
                            .font(.caption).foregroundStyle(chrome.textMuted).lineLimit(2)
                    }
                }
                Image(systemName: "chevron.down").font(.caption).foregroundStyle(chrome.textMuted).accessibilityHidden(true)
            }
            .padding(.leading, browser.canGoBack ? 0 : KardsMetrics.s2)
            .frame(maxWidth: .infinity, minHeight: KardsMetrics.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Choisir une fiche du stock")
    }

    @ViewBuilder private func pageAction(_ card: StockItem) -> some View {
        if draftPending == card.id || queue.unconfirmed.contains(card.id) {
            pageButton("Vérifier", "doc.badge.clock") { askToFinish(card, link: nil, draft: true) }
                .accessibilityLabel("Confirmer que Vinted a enregistré le brouillon de \(card.name)")
        } else if page == .create && inSeries {
            pageButton("Série", "square.stack.3d.up") { handle("series") }
        } else if page == .create && canSaveDraft {
            pageButton("Brouillon", "sparkles") { handle("all") }
                .accessibilityLabel("Remplir et enregistrer en brouillon privé")
        } else if page == .create || page == .edit {
            pageButton("Profils", "slider.horizontal.3") { handle("options") }
        } else if page == .listing {
            pageButton("Lier", "link") { handle("link") }
                .accessibilityLabel(inSeries ? "Lier et passer à la suivante" : "Lier cette annonce")
        } else if !card.isListedOnVinted && inSeries {
            pageButton("Publiée ?", "checkmark") { askToFinish(card, link: nil) }
                .accessibilityLabel("Confirmer la publication de \(card.name)")
        } else {
            KardsIconButton("plus", label: "Nouvelle annonce") { handle("new") }
        }
    }

    private func pageButton(_ label: String, _ icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: KardsMetrics.s2) {
                Image(systemName: icon)
                if !typeSize.isAccessibilitySize { Text(label) }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, KardsMetrics.s3)
            .frame(minWidth: KardsMetrics.touch, minHeight: KardsMetrics.touch)
            .background(ink.opacity(0.09), in: Capsule())
            .overlay { Capsule().stroke(ink.opacity(0.15), lineWidth: 1) }
        }.buttonStyle(.plain).accessibilityLabel(label)
    }
}
