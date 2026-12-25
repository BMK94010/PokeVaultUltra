import SwiftUI
import SwiftData
import UIKit

/// Pro-only URSSAF Declaration Export (monthly/quarterly), Compliant Micro-Entreprise Invoice PDF, and Interactive Anti-Counterfeit Checklist.
struct URSSAFAndInvoiceView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppContainer.self) private var container
    @Query(sort: \SaleRecord.date, order: .reverse) private var allSales: [SaleRecord]

    @State private var tab = 0
    @State private var buyerName = ""
    @State private var itemDesc = ""
    @State private var amountText = ""
    @State private var shareURL: URL?

    // Interactive Anti-Counterfeit Checklist
    @State private var checks: [Bool] = Array(repeating: false, count: 6)
    private let fakeCheckItems = [
        "Police de texte nette & accents français corrects (é, è, ê, à)",
        "Texture gravée (empreintes digitales) visible sur Full Art / SAR / SIR",
        "Tranche noire centrale visible sur le côté de la carte (FR/EN)",
        "Dos bleu Pokémon contrasté (pas délavé ni trop violet)",
        "Symbole d'énergie proportionné et aligné",
        "Holographisme diagonal fluide (pas de reflet arc-en-ciel vertical plat)"
    ]

    private var proSalesThisMonth: [SaleRecord] {
        let cal = Calendar.current
        let now = Date()
        return allSales.filter { !$0.isPersonal && cal.isDate($0.date, equalTo: now, toGranularity: .month) }
    }

    private var proSalesThisYear: [SaleRecord] {
        let cal = Calendar.current
        let now = Date()
        return allSales.filter { !$0.isPersonal && cal.isDate($0.date, equalTo: now, toGranularity: .year) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    Picker("Module", selection: $tab) {
                        Text("URSSAF Pro").tag(0)
                        Text("Facture PDF").tag(1)
                        Text("Anti-Faux").tag(2)
                    }
                    .pickerStyle(.segmented)

                    if tab == 0 {
                        urssafSection
                    } else if tab == 1 {
                        invoiceSection
                    } else {
                        antiFakeSection
                    }
                }
                .padding()
            }
            .background(KardsTokens.canvas)
            .navigationTitle("Comptabilité")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fermer") { dismiss() } }
            }
            .sheet(item: Binding(
                get: { shareURL.map { ShareableURL(url: $0) } },
                set: { if $0 == nil { shareURL = nil } }
            )) { ShareSheet(activityItems: [$0.url]) }
        }
    }

    private var urssafSection: some View {
        let monthCA = proSalesThisMonth.reduce(0.0) { $0 + $1.grossAmountEUR }
        let monthTax = monthCA * (container.effectiveTaxRatePercent / 100.0)
        let yearCA = proSalesThisYear.reduce(0.0) { $0 + $1.grossAmountEUR }
        let persoCount = allSales.filter(\.isPersonal).count

        return VStack(alignment: .leading, spacing: 12) {
            Text("Déclaration Micro-Entreprise (Ventes Pro uniquement)")
                .font(KardsFont.sectionTitle)
            Text("Les \(persoCount) ventes Perso (Collection PC) sont automatiquement exclues.")
                .font(.caption)
                .foregroundStyle(KardsTokens.textSecondary)

            HStack {
                VStack(alignment: .leading) {
                    Text("CA Pro du mois").font(.footnote).foregroundStyle(KardsTokens.textSecondary)
                    Text(monthCA.formattedEUR()).font(.title3.bold()).monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("URSSAF (\(String(format: "%.1f", container.effectiveTaxRatePercent))%)").font(.footnote).foregroundStyle(KardsTokens.textSecondary)
                    Text(monthTax.formattedEUR()).font(.title3.bold()).foregroundStyle(KardsTokens.warning).monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }

            Divider().overlay(KardsTokens.hairline)

            HStack {
                Text("Cumul annuel Pro")
                    .font(.footnote)
                    .foregroundStyle(KardsTokens.textSecondary)
                Spacer()
                Text("\(yearCA.formattedEUR()) / 188 700 €")
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .font(.footnote.bold())
                    .monospacedDigit()
            }

            Button {
                exportURSSAFCSV()
            } label: {
                Label("Exporter Livre des Recettes Pro (CSV Excel FR)", systemImage: "square.and.arrow.up")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsProminentStyle())
        }
        .kardsCard()
    }

    private var invoiceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Facture Client Micro-Entreprise")
                .font(KardsFont.sectionTitle)
            TextField("Client (Nom / Pseudo Vinted)", text: $buyerName).textFieldStyle(.roundedBorder)
            TextField("Désignation (ex: Dracaufeu ex 151 NM)", text: $itemDesc).textFieldStyle(.roundedBorder)
            TextField("Montant TTC (€)", text: $amountText).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)

            Button {
                generateInvoicePDF()
            } label: {
                Label("Générer Facture PDF (art. 293 B CGI)", systemImage: "doc.richtext.fill")
                    .font(.subheadline.bold())
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(KardsProminentStyle())
            .disabled(buyerName.isEmpty || itemDesc.isEmpty)
        }
        .kardsCard()
    }

    private var antiFakeSection: some View {
        let passed = checks.filter { $0 }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Checklist Anti-Contrefaçon")
                    .font(KardsFont.sectionTitle)
                Spacer()
                Text("\(passed)/\(checks.count)")
                    .font(.footnote.bold())
                    .foregroundStyle(passed == checks.count ? KardsTokens.gain : KardsTokens.warning)
            }

            ForEach(checks.indices, id: \.self) { i in
                Button {
                    checks[i].toggle()
                    Haptics.selection()
                } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: checks[i] ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(checks[i] ? KardsTokens.gain : KardsTokens.textSecondary)
                        Text(fakeCheckItems[i])
                            .font(.footnote)
                            .foregroundStyle(KardsTokens.text)
                            .multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .kardsCard()
    }

    private func exportURSSAFCSV() {
        var rows = ["Numero;Date;Client;Article;Canal;Montant_Brut_EUR;URSSAF_EUR"]
        let df = DateFormatter()
        df.dateFormat = "dd/MM/yyyy"
        for s in proSalesThisYear {
            let tax = s.grossAmountEUR * (container.effectiveTaxRatePercent / 100.0)
            rows.append("\(s.receiptNumber);\(df.string(from: s.date));\(s.buyerName);\(s.itemName);\(s.channel.label);\(String(format: "%.2f", s.grossAmountEUR));\(String(format: "%.2f", tax))")
        }
        let csv = "\u{FEFF}" + rows.joined(separator: "\n")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("URSSAF_Livre_Recettes_Pro.csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        shareURL = url
        Haptics.notification(.success)
    }

    private func generateInvoicePDF() {
        let amount = Double(amountText.replacingOccurrences(of: ",", with: ".")) ?? 0
        let bounds = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            let titleAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 22)]
            let bodyAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 13)]
            let mutedAttrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11), .foregroundColor: UIColor.darkGray]

            ("FACTURE — POKÉVAULT PRO" as NSString).draw(at: CGPoint(x: 44, y: 48), withAttributes: titleAttrs)
            let df = DateFormatter(); df.dateStyle = .medium; df.locale = Locale(identifier: "fr_FR")
            ("Date : \(df.string(from: Date()))" as NSString).draw(at: CGPoint(x: 44, y: 84), withAttributes: bodyAttrs)
            ("Client : \(buyerName)" as NSString).draw(at: CGPoint(x: 44, y: 112), withAttributes: bodyAttrs)
            ("Désignation : \(itemDesc)" as NSString).draw(at: CGPoint(x: 44, y: 160), withAttributes: bodyAttrs)
            ("Total net à payer : \(amount.formattedEUR())" as NSString).draw(at: CGPoint(x: 44, y: 200), withAttributes: titleAttrs)
            ("TVA non applicable, art. 293 B du CGI — Micro-Entreprise." as NSString).draw(at: CGPoint(x: 44, y: 260), withAttributes: mutedAttrs)
        }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Facture_\(buyerName.replacingOccurrences(of: " ", with: "_")).pdf")
        try? data.write(to: url, options: .atomic)
        shareURL = url
        Haptics.notification(.success)
    }
}
