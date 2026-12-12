import SwiftUI

struct ProgressBanner: View {
    let title: String
    let progress: Double
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ProgressView()
                    .scaleEffect(0.8)
                    .tint(PVTheme.accentPrimary)
                Text(title)
                    .font(PVTypography.caption)
                    .foregroundStyle(PVTheme.textPrimary)
                Spacer()
                Text(detail)
                    .font(PVTypography.micro)
                    .foregroundStyle(PVTheme.textSecondary)
            }
            ProgressView(value: min(max(progress, 0), 1))
                .tint(PVTheme.accentPrimary)
        }
        .padding(12)
        .background(PVTheme.bgSurface)
        .clipShape(RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: PVTheme.cornerMedium, style: .continuous)
                .stroke(PVTheme.accentPrimary.opacity(0.4), lineWidth: 1)
        )
    }
}
