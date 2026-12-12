import SwiftUI

struct MetricCard: View {
    let title: String
    let value: String
    var deltaText: String? = nil
    var deltaPositive: Bool? = nil
    var icon: String? = nil
    var isCurrency: Bool = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(PVTheme.accentPrimary)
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
                    .currencyStyle()
            } else {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(PVTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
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
        .pvCardSurface(padding: 12)
    }
}
