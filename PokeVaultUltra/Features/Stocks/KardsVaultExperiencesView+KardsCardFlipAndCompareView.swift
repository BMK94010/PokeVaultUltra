import SwiftUI
import SwiftData

struct KardsCardFlipAndCompareView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    let item: StockItem

    @State private var isFlipped: Bool = false
    @State private var compareMode: Bool = false
    @State private var curtainRatio: CGFloat = 0.5
    @State private var macroLoupePoint: CGPoint? = nil

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                VStack(spacing: 18) {
                    Picker("Mode", selection: $compareMode) {
                        Text("Flip 3D Recto/Verso").tag(false)
                        Text("Comparateur Rideau").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)

                    if compareMode {
                        GeometryReader { geo in
                            let w = geo.size.width
                            let h = geo.size.height
                            let splitX = max(24, min(w - 24, w * curtainRatio))

                            ZStack {
                                // Right layer: Official Scan
                                AsyncCachedImage(urlString: item.imageURLString, localFilename: nil, fallbackText: item.name)
                                    .frame(width: w, height: h)
                                    .clipped()

                                // Left layer: Local real photo clipped to splitX
                                AsyncCachedImage(urlString: nil, localFilename: item.localImageFilename, fallbackText: "Photo locale")
                                    .frame(width: w, height: h)
                                    .clipped()
                                    .mask(
                                        HStack(spacing: 0) {
                                            Rectangle().frame(width: splitX)
                                            Spacer(minLength: 0)
                                        }
                                    )

                                // Vertical curtain handle
                                Rectangle()
                                    .fill(.white)
                                    .frame(width: 2, height: h)
                                    .position(x: splitX, y: h / 2)

                                Circle()
                                    .fill(accent)
                                    .frame(width: 34, height: 34)
                                    .overlay(Image(systemName: "arrow.left.and.right").font(.footnote.bold()).foregroundStyle(.white))
                                    .shadow(radius: 6)
                                    .position(x: splitX, y: h / 2)
                            }
                            .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { val in
                                        curtainRatio = max(0.08, min(0.92, val.location.x / max(w, 1)))
                                    }
                            )
                        }
                        .frame(height: 390)
                        .padding(.horizontal, 24)

                        Text("Gauche : Photo réelle · Droite : Scan officiel")
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(theme.textSecondary)
                    } else {
                        ZStack {
                            if !isFlipped {
                                GeometryReader { geo in
                                    ZStack {
                                        AsyncCachedImage(
                                            urlString: item.imageURLString,
                                            localFilename: item.localImageFilename,
                                            fallbackText: item.name
                                        )
                                        .frame(width: geo.size.width, height: geo.size.height)
                                        .clipShape(RoundedRectangle(cornerRadius: KardsMetrics.rL, style: .continuous))

                                        // Loupe Macro ×4 while holding finger
                                        if let pt = macroLoupePoint {
                                            AsyncCachedImage(
                                                urlString: item.imageURLString,
                                                localFilename: item.localImageFilename,
                                                fallbackText: item.name
                                            )
                                            .frame(width: geo.size.width, height: geo.size.height)
                                            .scaleEffect(3.4, anchor: UnitPoint(
                                                x: max(0, min(1, pt.x / max(geo.size.width, 1))),
                                                y: max(0, min(1, pt.y / max(geo.size.height, 1)))
                                            ))
                                            .frame(width: 112, height: 112)
                                            .clipShape(Circle())
                                            .overlay(Circle().strokeBorder(accent, lineWidth: 2.5))
                                            .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
                                            .position(x: pt.x, y: max(60, pt.y - 78))
                                            .allowsHitTesting(false)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .gesture(
                                        DragGesture(minimumDistance: 12)
                                            .onChanged { val in macroLoupePoint = val.location }
                                            .onEnded { _ in macroLoupePoint = nil }
                                    )
                                }
                                .frame(height: 390)
                            } else {
                                VStack(spacing: 14) {
                                    KardsMonogram(size: 46, accent: accent)
                                    Text("VERSO & CONTRÔLE")
                                        .kardsFont(12, weight: .bold)
                                        .tracking(2)
                                        .foregroundStyle(accent)
                                    Text(item.name)
                                        .font(.headline)
                                        .foregroundStyle(theme.textPrimary)
                                    Text("État : \(item.condition.label) · Langue : \(item.language.label)")
                                        .font(.footnote)
                                        .foregroundStyle(theme.textSecondary)
                                    Text("Emplacement : \(item.storageLocation.isEmpty ? "Non assigné" : item.storageLocation)")
                                        .font(.footnote.monospacedDigit())
                                        .foregroundStyle(theme.textPrimary)
                                    Text(String(format: "PRU %.2f €  ·  Cote %.2f €", item.purchasePriceUnit, item.marketQuoteUnit))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.75)
                                        .font(.subheadline.bold().monospacedDigit())
                                        .foregroundStyle(accent)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 390)
                                .kardsCard(theme: theme, radius: 20, padding: 20, borderTint: accent)
                                .rotation3DEffect(.degrees(180), axis: (x: 0, y: 1, z: 0))
                            }
                        }
                        .padding(.horizontal, 28)
                        .rotation3DEffect(.degrees(isFlipped ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                        .onTapGesture {
                            KardsMotion.animate(KardsMotion.spatial) { isFlipped.toggle() }
                            KardsSoundHaptics.curveTick()
                        }

                        Text("Touche pour retourner en 3D · Glisse le doigt pour la Loupe Macro ×4")
                            .font(.footnote)
                            .foregroundStyle(theme.textSecondary)
                    }

                    Spacer()
                }
                .padding(.top, 12)
            }
            .navigationTitle(item.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
