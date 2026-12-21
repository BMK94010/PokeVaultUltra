import SwiftUI

struct UndoBannerView: View {
    let action: UndoableValidationAction
    let onUndo: () -> Void

    private var label: String {
        switch action.type {
        case .accepted: return "Ajoutée : \(action.card.name)"
        case .discarded: return "Ignorée : \(action.card.name)"
        case .requeued: return "Renvoyée /queue : \(action.card.name)"
        }
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: action.type == .accepted ? "checkmark.circle.fill" : "arrow.uturn.backward.circle.fill")
                .foregroundStyle(action.type == .accepted ? .green : .orange)
            Text(label)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .lineLimit(1)
            Spacer(minLength: 4)
            Button("Annuler", action: onUndo)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.yellow)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.82), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }
}
