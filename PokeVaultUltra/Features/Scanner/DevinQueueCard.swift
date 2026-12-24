import SwiftUI

/// Scanner « File Devin » card: photos waiting for the next batch, with the countdown to the send.
struct DevinQueueCard: View {
    let count: Int
    let deadline: Date

    private let slots = LiveScannerDevinAutoPipeline.maxPhotosPerMessage
    private let window = LiveScannerDevinAutoPipeline.batchWindowSeconds

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = max(0, deadline.timeIntervalSince(context.date))
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(KardsTokens.accent(.pro))
                        .frame(width: 30, height: 30)
                        .background(KardsTokens.accent(.pro).opacity(0.14), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("File Devin · \(count)/\(slots) photos")
                            .font(.subheadline.bold())
                            .foregroundStyle(.white)
                        Text("Envoi dans \(Int(remaining.rounded(.up))) s ou à la \(slots)ᵉ photo")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .monospacedDigit()
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: 6) {
                    ForEach(0..<slots, id: \.self) { index in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(index < count ? KardsTokens.accent(.pro).opacity(0.85) : Color.clear)
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.white.opacity(index < count ? 0 : 0.25), lineWidth: 1))
                            .aspectRatio(0.72, contentMode: .fit)
                    }
                }
                .frame(maxHeight: 54)
                ProgressView(value: min(1, max(0, 1 - remaining / window)))
                    .tint(KardsTokens.accent(.pro))
            }
            .padding(14)
            .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("File Devin : \(count) photo(s) sur \(slots), envoi dans \(Int(remaining.rounded(.up))) secondes")
        }
    }
}
