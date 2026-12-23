import SwiftUI
import Charts

struct PortfolioEvolutionChart: View {
    let snapshots: [PriceSnapshot]
    @Binding var timeframe: ChartTimeframe

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Évolution du portefeuille")
                    .font(KardsFont.cardTitle)
                    .foregroundStyle(KardsTokens.text)
                Spacer()
                HStack(spacing: 4) {
                    ForEach(ChartTimeframe.allCases) { tf in
                        Button {
                            timeframe = tf
                            Haptics.selection()
                        } label: {
                            Text(tf.rawValue)
                                .font(KardsFont.micro)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .foregroundStyle(timeframe == tf ? KardsTokens.onAccent : KardsTokens.textSecondary)
                                .background(timeframe == tf ? KardsTokens.accent() : KardsTokens.surfaceElevated)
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
                            colors: [KardsTokens.accent().opacity(0.35), KardsTokens.accent().opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("Date", snap.date),
                        y: .value("Valeur", snap.valueEUR)
                    )
                    .foregroundStyle(KardsTokens.accent())
                    .lineStyle(StrokeStyle(lineWidth: 2.5))
                    .interpolationMethod(.catmullRom)
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [3]))
                            .foregroundStyle(KardsTokens.hairline)
                        AxisValueLabel {
                            if let val = value.as(Double.self) {
                                Text("\(Int(val)) €")
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                    .font(KardsFont.micro)
                                    .foregroundStyle(KardsTokens.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 170)
            } else {
                Text("Actualisez les cotes pour alimenter la courbe d'évolution.")
                    .font(KardsFont.caption)
                    .foregroundStyle(KardsTokens.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 90, alignment: .center)
            }
        }
        .kardsCard()
    }
}
