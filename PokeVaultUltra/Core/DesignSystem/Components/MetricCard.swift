import SwiftUI

struct MetricCard: View {
    let title: String
    let value: String
    var deltaText: String? = nil
    var deltaPositive: Bool? = nil
    var icon: String? = nil
    var iconTint: Color = PVTheme.accentPrimary
    var isCurrency: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(iconTint)
                        .frame(width: 24, height: 24)
                        .background(iconTint.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                Text(title)
                    .font(PVTypography.caption)
                    .foregroundStyle(PVTheme.textSecondary)
                    .lineLimit(1)
            }

            if isCurrency {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(PVTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
                    .currencyStyle()
            } else {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(PVTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .contentTransition(.numericText())
            }

            if let deltaText {
                let color: Color = {
                    guard let deltaPositive else { return PVTheme.textSecondary }
                    return deltaPositive ? PVTheme.positive : PVTheme.negative
                }()
                HStack(spacing: 3) {
                    if let deltaPositive {
                        Image(systemName: deltaPositive ? "arrow.up.right" : "arrow.down.right")
                            .font(.system(size: 10, weight: .bold))
                    }
                    Text(deltaText)
                        .font(PVTypography.micro)
                }
                .foregroundStyle(color)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pvCardSurface(padding: 13)
    }
}
