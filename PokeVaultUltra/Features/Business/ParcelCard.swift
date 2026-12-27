import SwiftUI

/// One parcel: who, where it stands, the next step in one tap, messages and printing.
struct ParcelCard<PrintMenu: View>: View {
    let parcel: Parcel
    let onStatus: (ParcelStatus) -> Void
    let onCopy: (_ message: String, _ toast: String) -> Void
    let onDelete: () -> Void
    var onProof: () -> Void = {}
    @ViewBuilder let printMenu: () -> PrintMenu

    private var nextStep: (status: ParcelStatus, title: String)? {
        switch parcel.status {
        case .toPrepare: return (.packed, "Marquer emballé")
        case .packed: return (.shipped, "Marquer expédié")
        case .shipped, .issue: return (.delivered, "Marquer livré")
        case .delivered: return nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack(alignment: .firstTextBaseline, spacing: KardsMetrics.s2) {
                Text(parcel.recipientName.isEmpty ? "Destinataire inconnu" : parcel.recipientName)
                    .kardsText(.bodyStrong).foregroundStyle(KardsTokens.text).lineLimit(1)
                Spacer(minLength: 0)
                StatusBadge(text: parcel.status.label, color: parcel.status.color, icon: parcel.status.icon)
            }
            Text("\(parcel.carrier) · \(parcel.trackingNumber.isEmpty ? "Sans n° de suivi" : parcel.trackingNumber)")
                .kardsText(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(1)
            if !parcel.saleSummary.isEmpty {
                Text(parcel.saleSummary).kardsText(.caption).foregroundStyle(KardsTokens.textSecondary).lineLimit(2)
            }
            if parcel.status == .delivered {
                Label("Mails Vinted archivés à la prochaine lecture Gmail", systemImage: "archivebox")
                    .kardsText(.caption).foregroundStyle(KardsTokens.gain)
            }
            if let nextStep {
                KardsButton(nextStep.title, icon: nextStep.status.icon, compact: true) { onStatus(nextStep.status) }
            }
            HStack(spacing: KardsMetrics.s2) {
                Menu {
                    Button { onCopy(protectedMessage, "Message « Protégé » copié") } label: {
                        Label("Copier « Bien protégé »", systemImage: "shield")
                    }
                    Button { onCopy(droppedMessage, "Message « Déposé » copié") } label: {
                        Label("Copier « Colis déposé »", systemImage: "paperplane")
                    }
                } label: { Self.menuLabel("Message", icon: "text.bubble") }
                    .accessibilityLabel("Copier un message pour l'acheteur")
                printMenu()
                Menu {
                    ForEach([ParcelStatus.toPrepare, .packed, .shipped, .delivered, .issue]) { status in
                        Button { onStatus(status) } label: { Label(status.label, systemImage: status.icon) }
                            .disabled(status == parcel.status)
                    }
                    Divider()
                    Button(action: onProof) { Label("Preuve d'emballage", systemImage: "checkmark.seal") }
                    Button(role: .destructive, action: onDelete) { Label("Supprimer le colis", systemImage: "trash") }
                } label: { Self.menuLabel("Plus", icon: "ellipsis") }
                    .accessibilityLabel("Statut, preuve d'emballage ou suppression du colis")
            }
        }
    }

    private var protectedMessage: String {
        "Bonjour ! Ta commande (\(parcel.saleSummary.isEmpty ? "carte Pokémon" : parcel.saleSummary)) est bien protégée sous sleeve + toploader + carton rigide. Envoi très rapide !"
    }

    private var droppedMessage: String {
        let tracking = parcel.trackingNumber.isEmpty ? "" : " (suivi : \(parcel.trackingNumber))"
        return "Bonjour ! Ton colis est déposé chez \(parcel.carrier)\(tracking). Bonne réception et merci pour ta confiance !"
    }

    static func menuLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: KardsMetrics.s1) {
            Image(systemName: icon).accessibilityHidden(true)
            Text(title).lineLimit(1)
        }
        .kardsText(.caption)
        .foregroundStyle(KardsTokens.text)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(KardsTokens.surfaceRaised, in: Capsule())
        .contentShape(Capsule())
    }
}
