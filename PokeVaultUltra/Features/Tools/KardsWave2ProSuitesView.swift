import SwiftUI
import SwiftData
import LocalAuthentication

// MARK: - KARDS v11.0 Wave 2 — 5 Commercial Functional Suites (100 Ideas Pack)

// 1. Business Pro: Multi-Platform Margin Comparator + Pick-List + TVA Threshold + Convention Day
struct KardsBusinessCommercialHubView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StockItem.storageLocation) private var items: [StockItem]
    @Query(sort: \SaleRecord.date, order: .reverse) private var sales: [SaleRecord]
    @Query private var parcels: [Parcel]

    @State private var simSalePrice: Double = 45
    @State private var simPRU: Double = 18
    @State private var simSupplyCost: Double = 0.85
    @State private var salonCashSales: Double = 0
    @State private var salonCashBuys: Double = 0

    private var annualProCA: Double {
        let year = Calendar.current.component(.year, from: Date())
        return sales
            .filter { !$0.isPersonal && Calendar.current.component(.year, from: $0.date) == year }
            .reduce(0) { $0 + $1.grossAmountEUR }
    }

    private var pickListItems: [StockItem] {
        items.filter { !$0.isPersonal && $0.quantity > 0 && ($0.isListedInShop || $0.isListedOnVinted) }
            .sorted { $0.storageLocation < $1.storageLocation }
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)
        let urssaf = container.urssafRatePercent / 100.0

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // A. Multi-platform net margin comparator
                        VStack(alignment: .leading, spacing: 12) {
                            Text("MARGE NETTE MULTI-PLATEFORMES")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .tracking(1.4)
                                .foregroundStyle(accent)

                            HStack(spacing: 10) {
                                compactValueStepper("Prix vente", value: $simSalePrice, step: 5, theme: theme)
                                compactValueStepper("PRU", value: $simPRU, step: 2, theme: theme)
                            }

                            VStack(spacing: 8) {
                                platformRow("pokepoka.com", feePct: 0.02, urssaf: urssaf, theme: theme, accent: accent)
                                platformRow("Vinted", feePct: 0.00, urssaf: urssaf, theme: theme, accent: KardsTokens.info)
                                platformRow("Cardmarket", feePct: 0.05, urssaf: urssaf, theme: theme, accent: KardsTokens.info)
                                platformRow("eBay", feePct: 0.10, urssaf: urssaf, theme: theme, accent: KardsTokens.warning)
                                platformRow("TikTok Shop", feePct: 0.06, urssaf: urssaf, theme: theme, accent: KardsTokens.info)
                            }
                        }
                        .kardsCard(theme: theme)

                        // B. Seuil Micro-Entreprise & Franchise TVA
                        VStack(alignment: .leading, spacing: 10) {
                            let tvaCeiling: Double = 85000
                            let ratio = min(1.0, annualProCA / tvaCeiling)
                            HStack {
                                Text("SEUIL FRANCHISE TVA (ACHAT-REVENTE)")
                                    .kardsFont(11, weight: .bold, design: .monospaced)
                                    .foregroundStyle(theme.textSecondary)
                                Spacer()
                                Text(String(format: "%.1f %%", ratio * 100))
                                    .kardsFont(12, weight: .bold, design: .monospaced)
                                    .foregroundStyle(ratio > 0.85 ? KardsTokens.loss : accent)
                            }
                            Text(String(format: "%.0f € / %.0f €", annualProCA, tvaCeiling))
                                .font(.title3.bold().monospaced())
                                .foregroundStyle(theme.textPrimary)
                            ProgressView(value: ratio)
                                .tint(ratio > 0.85 ? KardsTokens.loss : accent)
                            Text("Colis en attente : \(parcels.filter { $0.status == .toPrepare }.count) · URSSAF \(String(format: "%.1f", container.urssafRatePercent)) %")
                                .font(.caption)
                                .foregroundStyle(theme.textSecondary)
                        }
                        .kardsCard(theme: theme)

                        // C. Mode Journée Salon / Convention
                        VStack(alignment: .leading, spacing: 10) {
                            Text("COMPTEUR JOURNÉE SALON / BROCANTE")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(accent)
                            HStack(spacing: 10) {
                                compactValueStepper("Ventes cash", value: $salonCashSales, step: 10, theme: theme)
                                compactValueStepper("Achats cash", value: $salonCashBuys, step: 10, theme: theme)
                            }
                            HStack {
                                Text("Balance nette journée")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(theme.textSecondary)
                                Spacer()
                                let netDay = salonCashSales - salonCashBuys
                                Text(String(format: "%+.0f €", netDay))
                                    .font(.headline.bold().monospaced())
                                    .foregroundStyle(netDay >= 0 ? KardsTokens.gain : KardsTokens.loss)
                            }
                        }
                        .kardsCard(theme: theme)

                        // D. Pick-List Optimisée par Emplacement
                        VStack(alignment: .leading, spacing: 10) {
                            Text("PICK-LIST OPTIMISÉE (\(pickListItems.count) LISTÉES)")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(theme.textSecondary)
                            ForEach(pickListItems.prefix(8)) { item in
                                HStack {
                                    Text(item.storageLocation.isEmpty ? "SANS ADRESSE" : item.storageLocation)
                                        .kardsFont(11, weight: .bold, design: .monospaced)
                                        .foregroundStyle(accent)
                                        .frame(width: 96, alignment: .leading)
                                    Text(item.name)
                                        .font(.subheadline)
                                        .foregroundStyle(theme.textPrimary)
                                        .lineLimit(1)
                                    Spacer()
                                    Text("×\(item.quantity)")
                                        .font(.caption.monospaced())
                                        .foregroundStyle(theme.textSecondary)
                                }
                            }
                        }
                        .kardsCard(theme: theme)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Arbitrage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func platformRow(_ name: String, feePct: Double, urssaf: Double, theme: KardsSurfaceTheme, accent: Color) -> some View {
        let fees = simSalePrice * feePct
        let tax = simSalePrice * urssaf
        let net = simSalePrice - simPRU - fees - tax - simSupplyCost
        return HStack {
            Text(name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(theme.textPrimary)
            Spacer()
            Text(String(format: "Frais %.0f%%", feePct * 100))
                .font(.caption.monospaced())
                .foregroundStyle(theme.textSecondary)
            Text(String(format: "%+.2f €", net))
                .kardsFont(13.5, weight: .bold, design: .monospaced)
                .foregroundStyle(net >= 0 ? accent : KardsTokens.loss)
                .frame(width: 78, alignment: .trailing)
        }
    }

    private func compactValueStepper(_ label: String, value: Binding<Double>, step: Double, theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.caption).foregroundStyle(theme.textSecondary)
            HStack {
                Button("-") { value.wrappedValue = max(0, value.wrappedValue - step); Haptics.selection() }
                    .frame(width: 28, height: 28)
                    .background(theme.surfaceElevated, in: Circle())
                Spacer()
                Text(String(format: "%.0f €", value.wrappedValue))
                    .font(.subheadline.bold().monospaced())
                    .foregroundStyle(theme.textPrimary)
                Spacer()
                Button("+") { value.wrappedValue += step; Haptics.selection() }
                    .frame(width: 28, height: 28)
                    .background(theme.surfaceElevated, in: Circle())
            }
        }
        .padding(10)
        .background(theme.surfaceElevated.opacity(0.6), in: RoundedRectangle(cornerRadius: 12))
    }
}

// 2. Collector Vault Pro: Master Set Cost + National Pokédex + Protection Audit + Zero-Price Mode
struct KardsCollectorVaultHubView: View {
    @Environment(AppContainer.self) private var container
    @Environment(PrivacyManager.self) private var privacyManager
    @Environment(\.dismiss) private var dismiss
    @Query private var items: [StockItem]

    private var persoCards: [StockItem] {
        items.filter { container.activeWorkspace.matches(isPersonal: $0.isPersonal) && $0.quantity > 0 }
    }

    private var highValueUnprotected: [StockItem] {
        persoCards.filter { $0.marketQuoteUnit >= 50 && ($0.gradingCompanyRaw ?? "").isEmpty && !$0.notes.localizedCaseInsensitiveContains("toploader") }
    }

    private var uniqueSetCounts: [(set: String, count: Int, value: Double)] {
        let grouped = Dictionary(grouping: persoCards) { $0.setName.isEmpty ? "Sans série" : $0.setName }
        return grouped.map { ($0.key, $0.value.count, $0.value.reduce(0) { $0 + $1.totalMarketValue }) }
            .sorted { $0.value > $1.value }
    }

    var body: some View {
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        // Zero-Price Pure Collection Toggle
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Mode Zéro Prix (Collection Pure)")
                                    .font(.headline)
                                    .foregroundStyle(theme.textPrimary)
                                Text("Masque tous les montants € dans l'app")
                                    .font(.caption)
                                    .foregroundStyle(theme.textSecondary)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { privacyManager.isBlurred },
                                set: { privacyManager.isBlurred = $0; Haptics.selection() }
                            ))
                            .labelsHidden()
                            .tint(accent)
                        }
                        .kardsCard(theme: theme)

                        // Pokédex & Collection KPIs
                        HStack(spacing: 12) {
                            kpiBox(title: "POKÉDEX", value: "\(min(1025, Set(persoCards.map(\.name)).count)) / 1025", accent: accent, theme: theme)
                            kpiBox(title: "SÉRIES", value: "\(uniqueSetCounts.count)", accent: KardsTokens.info, theme: theme)
                        }

                        // Protection Alert (> 50 €)
                        VStack(alignment: .leading, spacing: 8) {
                            Text("AUDIT PROTECTION (CARTES ≥ 50 €)")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(highValueUnprotected.isEmpty ? KardsTokens.gain : KardsTokens.warning)
                            if highValueUnprotected.isEmpty {
                                Text("Toutes vos pièces ≥ 50 € sont protégées ou gradées.")
                                    .font(.subheadline)
                                    .foregroundStyle(theme.textSecondary)
                            } else {
                                ForEach(highValueUnprotected.prefix(6)) { card in
                                    HStack {
                                        Text(card.name).font(.subheadline.weight(.medium)).foregroundStyle(theme.textPrimary).lineLimit(1)
                                        Spacer()
                                        Text(String(format: "%.0f €", card.marketQuoteUnit))
                                            .font(.caption.bold().monospaced())
                                            .foregroundStyle(KardsTokens.warning)
                                    }
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Master Set Progression
                        VStack(alignment: .leading, spacing: 10) {
                            Text("PROGRESSION PAR SÉRIE")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(theme.textSecondary)
                            ForEach(uniqueSetCounts.prefix(8), id: \.set) { entry in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(entry.set).font(.subheadline.weight(.semibold)).foregroundStyle(theme.textPrimary).lineLimit(1)
                                        Spacer()
                                        Text("\(entry.count) cartes · \(String(format: "%.0f €", entry.value))")
                                            .font(.caption.monospaced())
                                            .foregroundStyle(accent)
                                    }
                                    ProgressView(value: min(1.0, Double(entry.count) / 165.0))
                                        .tint(accent)
                                }
                            }
                        }
                        .kardsCard(theme: theme)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Collection")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } }
            }
        }
    }

    private func kpiBox(title: String, value: String, accent: Color, theme: KardsSurfaceTheme) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).kardsFont(10.5, weight: .bold, design: .monospaced).foregroundStyle(theme.textSecondary)
            Text(value).font(.title3.bold().monospaced()).foregroundStyle(accent)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kardsCard(theme: theme)
    }
}

// 3. System, Surfaces & Commercial Controls (4 Surfaces, Left-Handed, Sound ASMR, Face ID Pro)
struct KardsSystemStudioControlView: View {
    @Environment(AppContainer.self) private var container
    @Environment(\.dismiss) private var dismiss
    @State private var soundOn: Bool = KardsSoundHaptics.soundEnabled
    @State private var faceIDStatus: String = "Prêt"

    var body: some View {
        @Bindable var c = container
        let theme = container.surfaceTheme
        let accent = theme.accent(for: container.activeWorkspace)

        NavigationStack {
            ZStack {
                theme.canvas.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        // 4 Adaptive Surfaces
                        VStack(alignment: .leading, spacing: 12) {
                            Text("SURFACE & AMBIANCE KARDS")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .tracking(1.4)
                                .foregroundStyle(accent)

                            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                                ForEach(KardsSurfaceTheme.allCases) { s in
                                    let selected = container.surfaceTheme == s
                                    Button {
                                        KardsMotion.animate(KardsMotion.spatial) {
                                            container.surfaceTheme = s
                                        }
                                        Haptics.selection()
                                    } label: {
                                        HStack(spacing: 8) {
                                            Image(systemName: s.icon)
                                                .foregroundStyle(selected ? KardsTokens.onAccent : accent)
                                            Text(s.rawValue)
                                                .font(.caption.weight(.semibold))
                                                .foregroundStyle(selected ? KardsTokens.onAccent : theme.textPrimary)
                                                .lineLimit(1)
                                            Spacer()
                                        }
                                        .padding(12)
                                        .background(selected ? accent : theme.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Focus Mode
                        VStack(alignment: .leading, spacing: 10) {
                            Text("FOCUS MODE ACTIF")
                                .kardsFont(11, weight: .bold, design: .monospaced)
                                .foregroundStyle(theme.textSecondary)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(KardsFocusMode.allCases) { mode in
                                        let active = container.focusMode == mode
                                        Button {
                                            KardsMotion.animate(KardsMotion.snappy) { container.focusMode = mode }
                                            Haptics.selection()
                                        } label: {
                                            Label(mode.rawValue, systemImage: mode.icon)
                                                .font(.caption.weight(.semibold))
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 8)
                                                .background(active ? accent : theme.surfaceElevated, in: Capsule())
                                                .foregroundStyle(active ? KardsTokens.onAccent : theme.textPrimary)
                                        }
                                    }
                                }
                            }
                        }
                        .kardsCard(theme: theme)

                        // Ergonomie & Sécurité Pro
                        VStack(spacing: 14) {
                            Toggle("Mode Gaucher (contrôles inversés)", isOn: $c.leftHandedMode)
                                .tint(accent)
                            KardsOpticalDivider(theme: theme)
                            Toggle("Signature Sonore ASMR", isOn: $soundOn)
                                .tint(accent)
                                .onChange(of: soundOn) { _, val in
                                    KardsSoundHaptics.soundEnabled = val
                                    if val { KardsSoundHaptics.scannerLock() }
                                }
                            KardsOpticalDivider(theme: theme)
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Verrouillage Face ID Espace Pro")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(theme.textPrimary)
                                    Text(faceIDStatus)
                                        .font(.caption)
                                        .foregroundStyle(theme.textSecondary)
                                }
                                Spacer()
                                Button("Tester") {
                                    let ctx = LAContext()
                                    var err: NSError?
                                    if ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) {
                                        ctx.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Déverrouiller l'espace KARDS Pro") { ok, _ in
                                            DispatchQueue.main.async {
                                                faceIDStatus = ok ? "Vérifié ✓" : "Refusé"
                                            }
                                        }
                                    } else {
                                        faceIDStatus = "Biométrie indisponible"
                                    }
                                }
                                .font(.caption.bold())
                                .buttonStyle(KardsQuietStyle())
                            }
                        }
                        .foregroundStyle(theme.textPrimary)
                        .kardsCard(theme: theme)
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Apparence")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Fermer") { dismiss() } }
            }
        }
    }
}
