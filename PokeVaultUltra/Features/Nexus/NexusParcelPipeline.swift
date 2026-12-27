import SwiftUI

/// Where the parcels stand, as four linked steps: to prepare, packed, shipped, delivered.
struct NexusParcelPipeline: View {
    let parcels: [Parcel]
    @Environment(\.kards) private var k
    @Environment(AppContainer.self) private var container

    private static let steps: [(status: ParcelStatus, label: String, icon: String)] = [
        (.toPrepare, "À emballer", "shippingbox"),
        (.packed, "Emballé", "archivebox"),
        (.shipped, "En route", "paperplane"),
        (.delivered, "Livré", "checkmark")
    ]

    var body: some View {
        let issues = parcels.filter { $0.status == .issue }.count
        VStack(alignment: .leading, spacing: KardsMetrics.s2) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, step in
                    let count = parcels.filter { $0.status == step.status }.count
                    let urgent = index == 0 && count > 0
                    VStack(spacing: KardsMetrics.s1) {
                        ZStack {
                            if index > 0 {
                                Rectangle().fill(k.lineStrong).frame(height: 2)
                                    .padding(.trailing, 44).offset(x: -22)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Text("\(count)")
                                .kardsText(.callout).fontWeight(.bold).monospacedDigit()
                                .foregroundStyle(urgent ? KardsTokens.onAccentColor(for: container.activeWorkspace) : k.text)
                                .frame(width: 36, height: 36)
                                .background(urgent ? KardsTokens.accent(container.activeWorkspace) : k.surfaceRaised, in: Circle())
                                .overlay(Circle().strokeBorder(k.lineStrong, lineWidth: urgent ? 0 : 1))
                        }
                        Label(step.label, systemImage: step.icon)
                            .labelStyle(.titleOnly)
                            .kardsText(.caption)
                            .foregroundStyle(urgent ? k.text : k.textMuted)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(step.label) : \(count) colis")
                }
            }
            if issues > 0 {
                Label("\(issues) colis en litige", systemImage: "exclamationmark.triangle.fill")
                    .kardsText(.caption).foregroundStyle(k.loss)
            }
        }
        .frame(maxWidth: .infinity)
        .kardsCard(padding: KardsMetrics.s3)
    }
}
