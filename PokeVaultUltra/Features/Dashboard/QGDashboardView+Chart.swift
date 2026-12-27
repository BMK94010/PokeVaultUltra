import SwiftUI
import SwiftData
import OSLog

extension QGDashboardView {
    // MARK: - Interactive Touch-Scrubbing Chart

    func interactiveScrubChart(snapshots: [PriceSnapshot], accent: Color) -> some View {
        GeometryReader { geo in
            let points: [Double] = snapshots.map { $0.valueEUR }
            let minV = points.min() ?? 0
            let maxV = max((points.max() ?? 1), minV + 1)

            ZStack {
                if points.count < 2 {
                    Text("La courbe apparaîtra après deux relevés de cotes.")
                        .kardsText(.callout)
                        .foregroundStyle(k.textMuted)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                if let a = compareStart, let b = compareEnd, points.count >= 2, max(a, b) < points.count {
                    let step = geo.size.width / CGFloat(points.count - 1)
                    Rectangle()
                        .fill(accent.opacity(0.14))
                        .frame(width: max(CGFloat(abs(b - a)) * step, 2), height: geo.size.height)
                        .position(x: CGFloat(a + b) / 2 * step, y: geo.size.height / 2)
                }
                // Soft gradient area under curve
                Path { path in
                    for (idx, v) in points.enumerated() {
                        let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                        let normY = (v - minV) / (maxV - minV)
                        let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: geo.size.height))
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [accent.opacity(0.24), accent.opacity(0.0)], startPoint: .top, endPoint: .bottom))

                // Crisp curve stroke
                Path { path in
                    for (idx, v) in points.enumerated() {
                        let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                        let normY = (v - minV) / (maxV - minV)
                        let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                        if idx == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))

                // Live finger-scrub hairline & dot
                if let idx = scrubbedIndex, idx >= 0, idx < points.count {
                    let x = geo.size.width * CGFloat(idx) / CGFloat(max(points.count - 1, 1))
                    let normY = (points[idx] - minV) / (maxV - minV)
                    let y = geo.size.height * (1.0 - CGFloat(normY) * 0.85 - 0.08)
                    Rectangle()
                        .fill(k.lineStrong)
                        .frame(width: 1, height: geo.size.height)
                        .position(x: x, y: geo.size.height / 2)
                    Circle()
                        .fill(accent)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().strokeBorder(k.canvas, lineWidth: 2))
                        .position(x: x, y: y)
                }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        guard snapshots.count >= 2 else { return }
                        let ratio = min(max(val.location.x / max(geo.size.width, 1), 0), 1)
                        let nextIdx = Int(round(ratio * CGFloat(snapshots.count - 1)))
                        if compareMode {
                            let startRatio = min(max(val.startLocation.x / max(geo.size.width, 1), 0), 1)
                            compareStart = Int(round(startRatio * CGFloat(snapshots.count - 1)))
                            if nextIdx != compareEnd {
                                compareEnd = nextIdx
                                Haptics.selection()
                            }
                            return
                        }
                        if nextIdx != scrubbedIndex {
                            scrubbedIndex = nextIdx
                            Haptics.selection()
                        }
                    }
                    .onEnded { _ in
                        KardsMotion.animate(KardsMotion.snappy) { scrubbedIndex = nil }
                    }
            )
        }
    }

    struct RisingKey: Hashable {
        let workspace: WorkspaceScope
        let itemCount: Int
        let lastSync: Date?
    }

    static let risingWindowDays = 90
    static let risingLogger = Logger(subsystem: "com.pokevault.ultra", category: "dashboard")

    /// Items whose latest quote is above the one recorded before it, read from a bounded,
    /// newest-first fetch of per-item snapshots (last `risingWindowDays` days only).
    func risingItemCount(in scoped: [StockItem]) -> Int {
        let ids = Set(scoped.map(\.id))
        guard !ids.isEmpty else { return 0 }
        let cutoff = Calendar.current.date(byAdding: .day, value: -Self.risingWindowDays, to: Date()) ?? .distantPast
        let descriptor = FetchDescriptor<PriceSnapshot>(
            predicate: #Predicate { $0.isGlobalPortfolio == false && $0.date >= cutoff },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let recent: [PriceSnapshot]
        do {
            recent = try modelContext.fetch(descriptor)
        } catch {
            Self.risingLogger.error("Rising items fetch failed: \(error.localizedDescription, privacy: .public)")
            return 0
        }
        var latest: [UUID: Double] = [:]
        var rising = 0
        var settled = Set<UUID>()
        for snapshot in recent {
            guard let id = snapshot.item?.id, ids.contains(id), !settled.contains(id) else { continue }
            if let newest = latest[id] {
                if newest > snapshot.valueEUR { rising += 1 }
                settled.insert(id)
                if settled.count == ids.count { break }
            } else {
                latest[id] = snapshot.valueEUR
            }
        }
        return rising
    }

    func comparisonText(snapshots: [PriceSnapshot]) -> String {
        guard snapshots.count >= 2 else { return "Pas encore assez d'historique." }
        guard let a = compareStart, let b = compareEnd, a != b, max(a, b) < snapshots.count else {
            return "Glisse sur la courbe de la première date à la seconde."
        }
        if privacyManager.isBlurred { return "•••" }
        let first = snapshots[min(a, b)]
        let last = snapshots[max(a, b)]
        let delta = last.valueEUR - first.valueEUR
        let percent = first.valueEUR > 0 ? delta / first.valueEUR * 100 : 0
        let from = first.date.formatted(date: .abbreviated, time: .omitted)
        let to = last.date.formatted(date: .abbreviated, time: .omitted)
        return "\(from) → \(to) : \(formatSignedEUR(delta)) (\(String(format: "%+.1f", percent)) %)"
    }

    func formatCleanEUR(_ v: Double) -> String {
        if abs(v) >= 1000 {
            return String(format: "%.0f €", v)
        }
        return String(format: "%.2f €", v).replacingOccurrences(of: ".", with: ",")
    }

    func formatSignedEUR(_ v: Double) -> String {
        String(format: "%+.0f €", v)
    }
}
