import SwiftUI
import Charts

struct PortfolioEvolutionChart: View {
    let snapshots: [PriceSnapshot]
    @Binding var timeframe: ChartTimeframe

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Évolution du portefeuille")
                    .font(PVTypography.cardTitle)
                    .foregroundStyle(PVTheme.textPrimary)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(ChartTimeframe.allCases) { tf in
                        Button {
                            timeframe = tf
                            Haptics.selection()
                        } label: {
                            Text(tf.rawValue)
                                .font(PVTypography.micro)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .foregroundStyle(timeframe == tf ? .white : PVTheme.textSecondary)
                                .background(timeframe == tf ? PVTheme.accentPrimary : PVTheme.bgElevated)
                                .clipShape(Capsule())
                        }
                    }
                }
            }

            if snapshots.count >= 2 {
                Chart(snapshots) { snap in
                    AreaMark(
                        x: .value("Date", snap.date),
                        y: .value("Valeur", snap.valueEUR)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [PVTheme.accentPrimary.opacity(0.35), PVTheme.accentPrimary.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Date", snap.date),
                        y: .value("Valeur", snap.valueEUR)
                    )
                    .foregroundStyle(PVTheme.accentPrimary)
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                            .foregroundStyle(PVTheme.borderSubtle)
                        AxisValueLabel {
                            if let val = value.as(Double.self) {
                                Text("\(Int(val)) €")
                                    .font(PVTypography.micro)
                                    .foregroundStyle(PVTheme.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 170)
            } else {
                Text("Actualisez les cotes pour alimenter la courbe d'évolution.")
                    .font(PVTypography.caption)
                    .foregroundStyle(PVTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 90, alignment: .center)
            }
        }
        .pvCardSurface()
    }
}
