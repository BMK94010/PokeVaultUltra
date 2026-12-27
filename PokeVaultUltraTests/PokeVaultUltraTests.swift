import XCTest
@testable import PokeVaultUltra

final class PokeVaultUltraTests: XCTestCase {

    // MARK: - FinancialCalculationsTests
    func testLotSplitProRataCalculation() {
        let items = [
            LotSplitInputItem(name: "Dracaufeu", marketQuoteEUR: 150, quantity: 1),
            LotSplitInputItem(name: "Pikachu", marketQuoteEUR: 50, quantity: 1)
        ]
        let result = LotSplitCalculator.split(totalLotCostEUR: 100, items: items)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result[0].allocatedPRUUnitEUR, 75.0, accuracy: 0.01)
        XCTAssertEqual(result[1].allocatedPRUUnitEUR, 25.0, accuracy: 0.01)
    }

    func testWeightedAveragePRU() {
        let pru = LotSplitCalculator.weightedAveragePRU(q1: 2, p1: 10.0, q2: 2, p2: 20.0)
        XCTAssertEqual(pru, 15.0, accuracy: 0.01)
    }

    func testGradingROICalculator() {
        let result = GradingROICalculator.evaluate(
            rawValueEUR: 100,
            estimatedGradedValueEUR: 250,
            company: .psa,
            customFeeEUR: 28,
            shippingAndInsuranceEUR: 12
        )
        XCTAssertEqual(result.netGainEUR, 110.0, accuracy: 0.01)
        XCTAssertTrue(result.isWorthGrading)
    }

    func testDeclarableAmountIsSumOfProSalesOfThePeriod() {
        func sale(_ amount: Double, personal: Bool, daysAgo: Int) -> SaleRecord {
            let record = SaleRecord(receiptNumber: "R", date: Calendar.current.date(byAdding: .day, value: -daysAgo, to: now)!,
                                    itemName: "A", quantitySold: 1, grossAmountEUR: amount, platformFeesEUR: 0,
                                    shippingCostEUR: 0, supplyCostEUR: 0, unitPurchaseCostEUR: 0, channel: .vinted)
            record.isPersonal = personal
            return record
        }
        let sales = [sale(100, personal: false, daysAgo: 0), sale(40, personal: true, daysAgo: 0),
                     sale(25, personal: false, daysAgo: 400)]

        let declarable = MicroEnterpriseCalculator.proSales(sales, inSame: .month, as: now)

        XCTAssertEqual(declarable.reduce(0) { $0 + $1.grossAmountEUR }, 100, accuracy: 0.001)
    }

    private var now: Date { Date() }

    func testMicroEnterpriseURSSAFSummary() {
        let sale = SaleRecord(
            receiptNumber: "REC-2026-0001",
            date: Date(),
            itemName: "Dracaufeu ex",
            quantitySold: 1,
            grossAmountEUR: 100,
            platformFeesEUR: 0,
            shippingCostEUR: 0,
            supplyCostEUR: 0.5,
            unitPurchaseCostEUR: 50,
            channel: .vinted
        )
        let summary = MicroEnterpriseCalculator.summarize(sales: [sale], urssafRatePercent: 12.3)
        XCTAssertEqual(summary.monthlyRevenueEUR, 100.0, accuracy: 0.01)
        XCTAssertEqual(summary.monthlyURSSAFEUR, 12.3, accuracy: 0.01)
        XCTAssertEqual(summary.monthlyNetAfterTaxEUR, 37.2, accuracy: 0.01)
    }

    // MARK: - OCRParserTests
    func testOCRParserNoisyAndUnderSleeveCases() {
        let cases: [([String], String?, String?)] = [
            (["BASE", "Dracaufeu ex 330 PV", "199/165"], "Dracaufeu ex", "199/165"),
            (["Pikachu 60 PV", "SVP 085"], "Pikachu", "SVP085"),
            (["Noctali VMAX 310 PV", "215/203"], "Noctali VMAX", "215/203"),
            (["Mewtwo VSTAR", "GG44/GG70"], "Mewtwo VSTAR", "GG44/GG70"),
            (["Évoli", "TG11/TG30"], "Évoli", "TG11/TG30"),
            (["Tortank ex", "200 / 165"], "Tortank ex", "200/165"),
            (["Florizarre ex 340 PV", "198/165"], "Florizarre ex", "198/165"),
            (["Rayquaza VMAX", "SWSH 262"], "Rayquaza VMAX", "SWSH262"),
            (["Nymphali", "RC21/RC32"], "Nymphali", "RC21/RC32")
        ]

        for (lines, expectedName, expectedNum) in cases {
            let parsed = VisionOCRService.parseCardLines(lines)
            XCTAssertEqual(parsed.candidateName, expectedName)
            XCTAssertEqual(parsed.cardNumber, expectedNum)
        }
    }

    // MARK: - EmailSaleParserTests
    func testEmailSaleParserVintedAndCardmarket() {
        let vintedEmail = """
        Félicitations ! Votre article sur Vinted a été vendu.
        Article : Dracaufeu ex 199/165 FR NM
        Prix : 165,50 €
        Acheteur : poke_collector
        """
        let parsedVinted = EmailSaleParserService.parse(emailText: vintedEmail)
        XCTAssertNotNil(parsedVinted)
        XCTAssertEqual(parsedVinted?.channel, .vinted)
        XCTAssertEqual(parsedVinted?.amountEUR ?? 0, 165.50, accuracy: 0.01)
        XCTAssertEqual(parsedVinted?.buyerName, "poke_collector")

        let cmEmail = "Cardmarket - Vendu : Pikachu 173/165 pour 28.00 EUR"
        let parsedCM = EmailSaleParserService.parse(emailText: cmEmail)
        XCTAssertEqual(parsedCM?.channel, .cardmarket)
        XCTAssertEqual(parsedCM?.amountEUR ?? 0, 28.0, accuracy: 0.01)
    }

    // MARK: - CSVAndBackupTests
    func testCSVExportHasUTF8BOMAndSemicolons() {
        let item = StockItem(name: "Dracaufeu; ex", setName: "151", quantity: 1, purchasePriceUnit: 100, marketQuoteUnit: 180)
        let csv = CSVExportManager.exportStockCSV(items: [item])
        XCTAssertTrue(csv.hasPrefix("\u{FEFF}"))
        XCTAssertTrue(csv.contains("\"Dracaufeu; ex\""))
        XCTAssertTrue(csv.contains("100,00"))
    }

    func testPreGradingCenteringPSA10() {
        let ok = PreGradingAnalyzer.evaluateCentering(left: 2.5, right: 2.5, top: 2.6, bottom: 2.4)
        XCTAssertTrue(ok.isPSA10CenteringEligible)

        let off = PreGradingAnalyzer.evaluateCentering(left: 4.0, right: 1.5, top: 2.5, bottom: 2.5)
        XCTAssertFalse(off.isPSA10CenteringEligible)
    }

    func testPriorityCatalogLoadsOffMainThreadThenServesMainThread() async {
        await PriorityBlocksCatalog.shared.load()
        let ready = await PriorityBlocksCatalog.shared.isReady
        XCTAssertTrue(ready)
        let sets = await MainActor.run { PriorityBlocksCatalog.shared.availableSets }
        XCTAssertFalse(sets.isEmpty)
    }

    func testPriorityBlocksFilteringAndVintedPsychoPricing() {
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("me06"))
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("sv03.5"))
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("sm12"))
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("xy1"))
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("g1"))
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("bw1"))
        XCTAssertFalse(PriorityBlocksCatalog.isAllowedSetId("swsh12"))
        XCTAssertFalse(PriorityBlocksCatalog.isAllowedSetId("base1"))

        XCTAssertEqual(VintedScriptProvider.psychologicalPrice(from: 20.15, addNegotiationBuffer: false), 20.90, accuracy: 0.01)
        XCTAssertEqual(VintedScriptProvider.psychologicalPrice(from: 20.00, addNegotiationBuffer: true), 22.90, accuracy: 0.01)
    }

    // MARK: - ScannerIntelligenceTests (v4.1.0)
    func testScannerOCRDigitRepairAndSetCodeExtraction() {
        XCTAssertEqual(ScannerIntelligenceEngine.repairCardNumberOCR("l99/I65"), "199/165")
        XCTAssertEqual(ScannerIntelligenceEngine.repairCardNumberOCR("O25/165"), "025/165")
        XCTAssertEqual(ScannerIntelligenceEngine.repairCardNumberOCR("SVP O85"), "SVP085")

        let parsed = VisionOCRService.parseCardLines(["Dracaufeu ex 330 PV", "MEW FR 199/165"])
        XCTAssertEqual(parsed.candidateName, "Dracaufeu ex")
        XCTAssertEqual(parsed.cardNumber, "199/165")
        XCTAssertEqual(parsed.hp, 330)
        XCTAssertEqual(parsed.setCode, "sv03.5")
        XCTAssertEqual(parsed.detectedLanguage, .fr)
    }

    func testScannerLevenshteinAndMultiFrameConsensus() {
        let sim = ScannerIntelligenceEngine.levenshteinSimilarity("dracaufev", "dracaufeu")
        XCTAssertGreaterThan(sim, 0.85)

        var voter = MultiFrameConsensusVoter()
        let cand = MatchedCardCandidate(
            id: "sv03.5-199",
            name: "Dracaufeu ex",
            setName: "151",
            setId: "sv03.5",
            cardNumber: "199",
            rarity: nil,
            imageURL: nil,
            estimatedEUR: 180,
            confidenceScore: 0.78
        )
        // First vote below 0.90 waits for confirmation
        XCTAssertNil(voter.vote(for: cand))
        // Second identical vote locks consensus with boosted confidence
        let winner = voter.vote(for: cand)
        XCTAssertNotNil(winner)
        XCTAssertEqual(winner?.id, "sv03.5-199")
        XCTAssertGreaterThan(winner?.confidenceScore ?? 0, 0.80)
    }

    func testGradedSlabLabelDetection() {
        let info = ScannerIntelligenceEngine.extractGradedSlabInfo(from: ["PSA", "GEM MT 10", "84920194"])
        XCTAssertEqual(info?.company, .psa)
        XCTAssertEqual(info?.grade, "10")
        XCTAssertEqual(info?.certNumber, "84920194")
    }

    func test30thAnniversarySetsAllowedAndRecognized() {
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("30th"))
        XCTAssertTrue(PriorityBlocksCatalog.isAllowedSetId("30th-c"))
        XCTAssertEqual(ScannerIntelligenceEngine.extractSetCode(from: ["30TH FR 025/128"]), "30th")
    }

    func testCardByteTrackerCooldownAndIoU() {
        var tracker = CardByteTracker()
        let box = CGRect(x: 0.2, y: 0.2, width: 0.5, height: 0.6)
        let t1 = tracker.update(detectedBox: box)
        XCTAssertNotNil(t1)
        let t2 = tracker.update(detectedBox: CGRect(x: 0.21, y: 0.21, width: 0.5, height: 0.6))
        XCTAssertEqual(t1?.id, t2?.id)
        if let id = t1?.id {
            tracker.markCooldown(trackId: id, cardId: "sv03.5-199")
            XCTAssertTrue(tracker.isInCooldown(trackId: id, cardId: "sv03.5-199"))
        }
    }

    func testThermalGovernorProfileIsValid() {
        let profile = ThermalGovernor.shared.currentProfile
        XCTAssertGreaterThan(profile.minFrameInterval, 0)
        XCTAssertFalse(profile.label.isEmpty)
    }

    func testEncryptedBackupAES256RoundTripAndWrongPassword() throws {
        let secret = Data("{\"vault\":\"PokeVaultUltra-v6\"}".utf8)
        let blob = try EncryptedBackupService.encrypt(plaintext: secret, password: "MegaPassword30th!")
        let restored = try EncryptedBackupService.decrypt(blob: blob, password: "MegaPassword30th!")
        XCTAssertEqual(restored, secret)
        XCTAssertThrowsError(try EncryptedBackupService.decrypt(blob: blob, password: "WrongPassword"))
    }

    func testSQLiteCatalogNormalizationAndDisambiguation() async {
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("025/198").localId, "25")
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("025/198").setTotal, "198")
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("215/165").localId, "215")
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("TG05/TG30").localId, "TG05")
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("GG01/GG70").localId, "GG01")
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("SV12/SV122").localId, "SV12")
        XCTAssertEqual(SQLiteCatalogService.normalizeCardNumber("SVP 085").localId, "SVP085")
        XCTAssertTrue(SQLiteCatalogService.normalizeCardNumber("SWSH260").isPromo)
        XCTAssertTrue(SQLiteCatalogService.normalizeCardNumber("SV-P").isPromo)

        let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent("test_catalog_\(UUID().uuidString).sqlite")
        let catalog = SQLiteCatalogService(databaseURL: tempURL)
        await catalog.upsertBatch([
            .init(cardId: "base1-4", localId: "4", setId: "base1", setCode: "BS", setName: "Set de Base", setTotal: 102, name: "Dracaufeu", hp: 120, rarity: "Holo", language: "fr", imageURL: ""),
            .init(cardId: "sv03-4", localId: "4", setId: "sv03", setCode: "OBF", setName: "Flammes Obsidiennes", setTotal: 197, name: "Mystherbe", hp: 60, rarity: "Common", language: "fr", imageURL: "")
        ])
        let hits = await catalog.matchCandidates(rawNumber: "004/102", candidateName: "Dracaufeu", hp: 120, setCode: nil, language: .fr, limit: 3)
        XCTAssertEqual(hits.first?.id, "base1-4")
    }

    func testQoLAutoTargetPriceAndClipboardTemplates() {
        XCTAssertEqual(QoLPreferences.autoTargetPrice(from: 20.0, markupPercent: 5.0), 21.90, accuracy: 0.01)
        XCTAssertEqual(QoLPreferences.autoTargetPrice(from: 3.0, markupPercent: 5.0), 3.0, accuracy: 0.5)
        let msg = QoLClipboardHelper.buyerShippedMessage(buyerName: "Lucas", trackingNumber: "MR123456")
        XCTAssertTrue(msg.contains("Lucas"))
        XCTAssertTrue(msg.contains("MR123456"))
    }

    func testCardLabelLinkNormalizationAndLookup() {
        XCTAssertEqual(CardLabelLinkStore.normalizeCode("  pv-042 \n"), "PV-042")
        let id = UUID()
        XCTAssertEqual(CardLabelLinkStore.extractCardUUID(from: "pokevault://card/\(id.uuidString)"), id)

        let item = StockItem(id: id, name: "Pikachu 30e", setName: "30e Anniversaire")
        let store = CardLabelLinkStore.shared
        let testCode = "TEST-PV-\(id.uuidString.prefix(6))"
        store.link(code: testCode, to: item)
        XCTAssertEqual(store.findItem(for: testCode.lowercased(), in: [item])?.id, id)
        store.unlink(code: testCode)
        XCTAssertNil(store.findLink(for: testCode))
    }

    func testScannerTurboEngineProrataAutoLockAndBurst() {
        let prus = LotPRUProrataCalculator.allocate(totalCostEUR: 100.0, marketValues: [150.0, 50.0])
        XCTAssertEqual(prus.count, 2)
        XCTAssertEqual(prus[0], 75.0, accuracy: 0.01)
        XCTAssertEqual(prus[1], 25.0, accuracy: 0.01)

        var tracker = AutoSetLockTracker()
        XCTAssertNil(tracker.record(setId: "30th", setName: "30e Anniversaire"))
        let locked = tracker.record(setId: "30th", setName: "30e Anniversaire")
        XCTAssertEqual(locked?.id, "30th")

        let now = Date()
        XCTAssertTrue(TurboBurstEvaluator.shouldAutoAdd(
            candidateId: "card-B",
            confidence: 0.87,
            isTurboMode: true,
            isBurstMode: true,
            isHandsFree: false,
            lastCardId: "card-A",
            lastAddedAt: now.addingTimeInterval(-0.6),
            now: now
        ))
        XCTAssertFalse(TurboBurstEvaluator.shouldAutoAdd(
            candidateId: "card-A",
            confidence: 0.90,
            isTurboMode: true,
            isBurstMode: true,
            isHandsFree: false,
            lastCardId: "card-A",
            lastAddedAt: now.addingTimeInterval(-1.0),
            now: now
        ))
    }

    func testDevinChatJSONFallbackParsing() {
        let reply = "Voici le JSON :\n```json\n{\"cardName\":\"Arceus V\",\"setName\":\"Stars Étincelantes\",\"cardNumber\":\"122/172\",\"estimatedMarketEUR\":\"4,50 €\"}\n```"
        let analysis = DevinCardExpertService.parseAnalysisJSON(in: reply)
        XCTAssertEqual(analysis?.cardName, "Arceus V")
        XCTAssertEqual(analysis?.cardNumber, "122/172")
        XCTAssertEqual(analysis?.language, "FR")
        XCTAssertEqual(analysis?.estimatedMarketEUR ?? 0, 4.5, accuracy: 0.001)
        XCTAssertNil(DevinCardExpertService.parseAnalysisJSON(in: "Analyse en cours…"))

        let json: [String: Any] = ["messages": [
            ["type": "devin_message", "message": "{\"cardName\":\"Ancienne\"}"],
            ["type": "user_message", "message": "photo"],
            ["type": "devin_message", "message": "{\"cardName\":\"Nouvelle\",\"estimatedMarketEUR\":12}"]
        ]]
        XCTAssertEqual(DevinCardExpertService.analysisFromMessages(json, after: 1)?.cardName, "Nouvelle")
        XCTAssertNil(DevinCardExpertService.analysisFromMessages(json, after: 3))
    }

    func testStockCSVParsesFrenchAndCardmarketHeaders() {
        let fr = StockCSVService.parse("\u{FEFF}Nom;Série;Numéro;Langue;Quantité;PRU;Cote;Emplacement\n\"Pikachu; promo\";151;025;JP;2;3,50;12,00;B1-P3")
        XCTAssertEqual(fr, [StockCSVService.Row(name: "Pikachu; promo", setName: "151", number: "025", language: "JP", quantity: 2, purchase: 3.5, quote: 12, location: "B1-P3")])
        let cm = StockCSVService.parse("Name,Expansion,Amount,Price\nCharizard ex,Obsidian Flames,1,25.5")
        XCTAssertEqual(cm.first?.name, "Charizard ex")
        XCTAssertEqual(cm.first?.quote, 25.5)
        XCTAssertTrue(StockCSVService.parse("foo;bar\n1;2").isEmpty)
    }

    func testDevinPromptIsSearchOnlyAndVersioned() {
        let prompt = DevinPrompt.cardSearch(channel: "FR", queued: true, extraNote: "", attachmentURL: "https://x")
        XCTAssertTrue(prompt.hasPrefix("/queue "))
        XCTAssertTrue(prompt.contains("[KARDS v\(DevinPrompt.version)]"))
        XCTAssertTrue(prompt.contains("\"priceSource\""))
        XCTAssertFalse(prompt.contains("viralTikTokHook"))
        XCTAssertFalse(prompt.contains("listingTitleSEO"))
        let parsed = DevinCardExpertService.parseAnalysisJSON(in: "{\"cardName\":\"Mew\",\"priceSource\":\"Cardmarket\"}")
        XCTAssertEqual(parsed?.priceSource, "Cardmarket")
    }

    func testDevinSealedPromptAsksForAProduct() {
        let sealed = DevinPrompt.cardSearch(channel: DevinCardChannel.sealedFR.rawValue, queued: true, extraNote: "", attachmentURL: "https://x")
        XCTAssertTrue(sealed.contains("Produit Scellé FR"))
        XCTAssertTrue(sealed.contains(DevinPrompt.sealedNote))
        let card = DevinPrompt.cardSearch(channel: DevinCardChannel.fr.rawValue, queued: true, extraNote: "", attachmentURL: "https://x")
        XCTAssertFalse(card.contains(DevinPrompt.sealedNote))
        XCTAssertTrue(DevinPrompt.cardBatch(channel: DevinCardChannel.sealedJP.rawValue, attachmentURLs: ["https://a"]).contains("photos de produits"))
        XCTAssertTrue(sealed.contains(DevinPrompt.sealedPriceRule))
        XCTAssertTrue(card.contains(DevinPrompt.cardPriceRule))
        XCTAssertFalse(card.contains("Aucun outil ni recherche web"))
    }

    func testDevinBatchPromptAndParsingKeepPhotoOrder() {
        let prompt = DevinPrompt.cardBatch(channel: "FR", attachmentURLs: ["https://a", "https://b"])
        XCTAssertTrue(prompt.hasPrefix("/queue "))
        XCTAssertTrue(prompt.contains("ATTACHMENT:\"https://a\"\nATTACHMENT:\"https://b\""))
        let json: [String: Any] = ["messages": [
            ["type": "devin_message", "message": "{\"cards\":[{\"cardName\":\"Mew\"},null,{\"cardName\":\"Pikachu\"}]}"]
        ]]
        let cards = DevinCardExpertService.batchAnalyses(json, baseline: nil, after: 0)
        XCTAssertEqual(cards?.count, 3)
        XCTAssertEqual(cards?[0]?.cardName, "Mew")
        XCTAssertNil(cards?[1] ?? nil)
        XCTAssertEqual(cards?[2]?.cardName, "Pikachu")
        XCTAssertNil(DevinCardExpertService.batchAnalyses(json, baseline: nil, after: 1))
    }

    func testDevinRouterDetectsJapaneseByNumberFormat() {
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Pikachu 001/SV-P", isSealedProduct: false), .jp)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Lugia V SAR 110/098", isSealedProduct: false), .jp)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Dracaufeu ex 199/165", isSealedProduct: false), .fr)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Display 151", isSealedProduct: true), .sealedFR)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: DevinAutoRouter.japaneseHint, isSealedProduct: false), .jp)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "", isSealedProduct: false), .fr)
    }

    func testDevinJSONObservedFormatsAndStrictValidation() {
        let bare = DevinCardExpertService.parseAnalysisJSON(in: "{\"cardName\":\"Pikachu\",\"language\":\"jp\",\"estimatedMarketEUR\":3}")
        XCTAssertEqual(bare?.language, "JP")
        let french = DevinCardExpertService.parseAnalysisJSON(in: "Résultat : {\"nom\":\"Dracaufeu\",\"numero\":\"4/102\",\"langue\":\"Français\",\"prix\":\"120 €\"}")
        XCTAssertEqual(french?.cardNumber, "4/102")
        XCTAssertEqual(french?.language, "FR")
        XCTAssertEqual(french?.estimatedMarketEUR ?? 0, 120, accuracy: 0.001)
        let numberString = DevinCardExpertService.parseAnalysisJSON(in: "{\"name\":\"Mew\",\"number\":151,\"priceEur\":9.5}")
        XCTAssertEqual(numberString?.cardNumber, "151")
        XCTAssertNil(DevinCardExpertService.parseAnalysisJSON(in: "{\"cardName\":\"Mew\",\"language\":\"KR\"}"))
        XCTAssertNil(DevinCardExpertService.parseAnalysisJSON(in: "{\"cardName\":\"Mew\",\"estimatedMarketEUR\":-4}"))
        XCTAssertNil(DevinCardExpertService.parseAnalysisJSON(in: "{\"cardName\":\"Mew\",\"estimatedMarketEUR\":250000}"))
    }

    func testVintedPhotoInjectionReadyOnlyWhenAllPhotosReachTheForm() {
        XCTAssertEqual(VintedPhotoInjection.outcome(from: "OK_3", expected: 3), .ready(3))
        XCTAssertEqual(VintedPhotoInjection.outcome(from: "OK_1", expected: 3), .partial(1))
        XCTAssertEqual(VintedPhotoInjection.outcome(from: "OK_0", expected: 0), .partial(0))
        XCTAssertEqual(VintedPhotoInjection.outcome(from: "NO_INPUT", expected: 2), .noInput)
        XCTAssertEqual(VintedPhotoInjection.outcome(from: "ERR_boom", expected: 2), .failed("boom"))
        XCTAssertEqual(VintedPhotoInjection.outcome(from: nil, expected: 2), .failed("pas de réponse de la page"))
        let script = VintedPhotoInjection.script(filesJSON: "[]").lowercased()
        XCTAssertFalse(script.contains(".click("))
        XCTAssertFalse(script.contains("submit"))
    }

    func testFiscalDAC7EarlyWarning() {
        let near = FiscalSummary(year: 2026, salesCount: 25, grossEUR: 500, purchaseCostEUR: 0, feesEUR: 0,
                                 netBeforeContributionsEUR: 0, contributionsEUR: 0)
        XCTAssertTrue(near.nearsDAC7)
        XCTAssertFalse(near.reachesDAC7)
        let reached = FiscalSummary(year: 2026, salesCount: 30, grossEUR: 500, purchaseCostEUR: 0, feesEUR: 0,
                                    netBeforeContributionsEUR: 0, contributionsEUR: 0)
        XCTAssertFalse(reached.nearsDAC7)
    }

    func testWeeklyAutoBackupIsDue() {
        let now = Date()
        XCTAssertTrue(KardsAutoBackup.isDue(now: now, last: nil))
        XCTAssertFalse(KardsAutoBackup.isDue(now: now, last: now.addingTimeInterval(-3 * 24 * 3600)))
        XCTAssertTrue(KardsAutoBackup.isDue(now: now, last: now.addingTimeInterval(-8 * 24 * 3600)))
    }

    func testDevinSessionStatesAndErrors() {
        XCTAssertEqual(DevinCardExpertService.humanState("suspended"), "en veille")
        XCTAssertEqual(DevinCardExpertService.humanState("finished"), "terminée")
        XCTAssertEqual(DevinCardExpertService.humanState("blocked"), "prête")
        XCTAssertTrue(DevinCardAPIError.httpError(401, "").errorDescription?.contains("Clé Devin") == true)
        XCTAssertTrue(DevinCardAPIError.httpError(404, "").errorDescription?.contains("Recréer") == true)
        XCTAssertTrue(DevinCardAPIError.httpError(429, "").errorDescription?.contains("Quota") == true)
    }

    func testHandsFreeAutoAddThreshold() {
        let now = Date()
        XCTAssertTrue(TurboBurstEvaluator.shouldAutoAdd(
            candidateId: "card-B", confidence: 0.89,
            isTurboMode: false, isBurstMode: false, isHandsFree: true,
            lastCardId: "card-A", lastAddedAt: now.addingTimeInterval(-2), now: now
        ))
        XCTAssertFalse(TurboBurstEvaluator.shouldAutoAdd(
            candidateId: "card-B", confidence: 0.80,
            isTurboMode: false, isBurstMode: false, isHandsFree: true,
            lastCardId: "card-A", lastAddedAt: now.addingTimeInterval(-2), now: now
        ))
    }

    func testOBSLiveOverlayProfitabilityAndHTML() {
        var state = OBSLiveOverlayState(boosterTitle: "30e Anniv", boosterStartPriceEUR: 6.0, boostersCount: 2, hits: [])
        XCTAssertEqual(state.totalCostEUR, 12.0, accuracy: 0.01)
        XCTAssertFalse(state.isProfitable)

        state.hits.append(OBSLiveHit(id: UUID(), cardName: "Dracaufeu", setName: "30th", quoteEUR: 25.0, timestamp: Date()))
        XCTAssertEqual(state.totalQuotesEUR, 25.0, accuracy: 0.01)
        XCTAssertEqual(state.netProfitEUR, 13.0, accuracy: 0.01)
        XCTAssertTrue(state.isProfitable)

        let html = OBSLocalHTTPServer.verticalOBSOverlayHTML()
        XCTAssertTrue(html.contains("1080px"))
        XCTAssertTrue(html.contains("1920px"))
        XCTAssertTrue(html.contains("/api/state.json"))
    }

    func testURSSAFCalendarDeadlines() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        let entries = KardsCalendarService.urssafEntries(year: 2027, calendar: calendar)
        XCTAssertEqual(entries.map(\.title), ["Déclaration URSSAF T4 2026", "Déclaration URSSAF T1 2027",
                                               "Déclaration URSSAF T2 2027", "Déclaration URSSAF T3 2027"])
        XCTAssertEqual(entries.map { calendar.component(.day, from: $0.start) }, [31, 30, 31, 31])
        XCTAssertEqual(Set(entries.map(\.key)).count, 4)
    }

    func testSalesCSVParsing() {
        let csv = "date;article;montant;acheteur;commande;plateforme\n2026-12-20;Dracaufeu ex 199/165;149,90;poke_fan94;VNT987654;Vinted\n;;0;;;\n"
        let rows = SalesCSVService.parse(csv)
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(rows.first?.amountEUR ?? 0, 149.90, accuracy: 0.001)
        XCTAssertEqual(rows.first?.orderRef, "VNT987654")
        XCTAssertEqual(rows.first?.channel, .vinted)
    }

    func testSalesCSVDateFormats() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        for raw in ["2026-12-20", "20/12/2026", "2026-12-20 14:30", "20/12/2026 14:30"] {
            let date = SalesCSVService.date(raw)
            XCTAssertNotNil(date, raw)
            XCTAssertEqual(date.map { calendar.dateComponents([.year, .month, .day], from: $0) },
                           DateComponents(year: 2026, month: 12, day: 20), raw)
        }
        XCTAssertNil(SalesCSVService.date(""))
        XCTAssertNil(SalesCSVService.date("pas une date"))
    }

    func testGmailSalesJSONParsing() {
        let reply = "Voici : {\"sales\":[{\"date\":\"2026-12-20\",\"article\":\"Lot de 2 sweat\",\"montant\":7.5,\"acheteur\":\"diabolorouge21\",\"commande\":\"VNT-1a29\",\"pokemon\":false},{\"date\":\"2026-10-23\",\"article\":\"Mega Darkrai ALT 116/084\",\"montant\":\"215,00\",\"acheteur\":\"cedco34\",\"commande\":\"VNT-1a16\",\"pokemon\":true}]}"
        let rows = GmailSalesSyncService.parseSales(in: reply) ?? []
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first?.isPersonal, true)
        XCTAssertEqual(rows.last?.amountEUR ?? 0, 215, accuracy: 0.001)
        XCTAssertEqual(rows.last?.isPersonal, false)
        XCTAssertNil(GmailSalesSyncService.parseSales(in: "OK Gmail"))
    }

    func testGmailPromptArchivesDeliveredSalesOnly() {
        let readOnly = GmailSalesSyncService.prompt(since: Date())
        XCTAssertTrue(readOnly.contains("ne modifie et ne supprime aucun mail"))
        let archive = GmailSalesSyncService.prompt(since: Date(), archive: ["1a29", "1a16"])
        XCTAssertTrue(archive.contains("1a29, 1a16"))
        XCTAssertTrue(archive.contains("retire seulement INBOX"))
        XCTAssertTrue(archive.contains("ne supprime aucun mail"))
    }
}
