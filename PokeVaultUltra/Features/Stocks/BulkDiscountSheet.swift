import SwiftUI

struct BulkDiscountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let itemCount: Int
    let onApply: (Double) -> Void

    @State private var selectedPercent: Double = 10

    private let presets: [Double] = [0, 5, 10, 15, 20, 25, 30]

    var body: some View {
        NavigationStack {
            Form {
                Group {
                Section("Remise globale sur \(itemCount) articles") {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 10) {
                        ForEach(presets, id: \.self) { pct in
                            Button {
                                selectedPercent = pct
                                Haptics.selection()
                            } label: {
                                Text(pct == 0 ? "0 %" : "-\(Int(pct)) %")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .foregroundStyle(selectedPercent == pct ? KardsTokens.onAccent : KardsTokens.text)
                                    .background(selectedPercent == pct ? KardsTokens.accent() : KardsTokens.surfaceElevated)
                                    .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rS, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)

                    Slider(value: $selectedPercent, in: 0...50, step: 1) {
                        Text("Remise")
                    }
                    Text(selectedPercent == 0 ? "Retirer toutes les soldes" : "Appliquer -\(Int(selectedPercent)) % sur les prix cibles")
                        .font(KardsFont.caption)
                        .foregroundStyle(KardsTokens.textSecondary)
                }
            }
                .listRowBackground(KardsListRowBackground())
            }
            .kardsListStyle()
            .navigationTitle("Solder en masse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Appliquer") {
                        onApply(selectedPercent)
                        dismiss()
                    }
                }
            }
        }
    }
}
