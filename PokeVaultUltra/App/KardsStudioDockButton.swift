import SwiftUI

/// Dock Studio button: a tap opens the 9:16 camera (recording starts on its red button), a long press opens the Studio hub.
struct KardsStudioDockButton: View {
    let isActive: Bool
    let mutedColor: Color
    let onRecord: () -> Void
    let onOpenStudio: () -> Void

    @State private var longPressFired = false

    var body: some View {
        Button {
            if longPressFired {
                longPressFired = false
                return
            }
            Haptics.impact(.medium)
            onRecord()
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    Circle()
                        .strokeBorder(KardsTokens.loss, lineWidth: 2)
                        .frame(width: 22, height: 22)
                    Circle()
                        .fill(KardsTokens.loss)
                        .frame(width: 12, height: 12)
                }
                .frame(height: 22)
                Text("Studio")
                    .kardsFont(10, weight: isActive ? .semibold : .medium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .foregroundStyle(isActive ? KardsTokens.studio : mutedColor)
            .padding(.horizontal, 4)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background {
                if isActive {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(KardsTokens.studio.opacity(0.14))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.35).onEnded { _ in
                longPressFired = true
                Haptics.impact(.heavy)
                onOpenStudio()
            }
        )
        .accessibilityLabel("Studio : ouvrir la caméra")
        .accessibilityHint("Ouvre la caméra 9:16 sans enregistrer. Appui long pour ouvrir le Studio.")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .accessibilityAction(named: "Ouvrir le Studio") { onOpenStudio() }
    }
}
