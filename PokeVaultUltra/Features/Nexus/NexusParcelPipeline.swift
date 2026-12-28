import SwiftUI

struct NexusParcelPipeline: View {
    enum Step: String, CaseIterable, Identifiable {
        case outgoing = "À envoyer", preparing = "À emballer", packed = "Emballés"
        case shipped = "En route", delivered = "Livrés", issue = "Litiges", all = "Tous"
        var id: String { rawValue }

        func matches(_ status: ParcelStatus) -> Bool {
            switch self {
            case .outgoing: return status == .toPrepare || status == .packed
            case .preparing: return status == .toPrepare
            case .packed: return status == .packed
            case .shipped: return status == .shipped
            case .delivered: return status == .delivered
            case .issue: return status == .issue
            case .all: return true
            }
        }
    }

    let counts: [ParcelStatus: Int]
    @Binding var selection: Step

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: KardsMetrics.s2) {
                    ForEach(Step.allCases) { step in
                        let count = counts.reduce(0) { $0 + (step.matches($1.key) ? $1.value : 0) }
                        KardsChip("\(step.rawValue) · \(count)", isSelected: selection == step) { selection = step }
                            .accessibilityLabel("\(step.rawValue), \(count) colis")
                            .id(step)
                    }
                }
            }
            .onChange(of: selection) { _, step in
                KardsMotion.animate(KardsMotion.quick) { reader.scrollTo(step, anchor: .center) }
            }
        }
    }
}
