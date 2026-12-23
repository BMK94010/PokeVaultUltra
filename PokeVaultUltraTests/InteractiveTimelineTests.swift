import XCTest
@testable import PokeVaultUltra

final class InteractiveTimelineTests: XCTestCase {

    func testSnapshotProgressionAndProfitabilityThreshold() {
        var project = InteractiveVideoTimelineProject(sourceVideoFileName: "booster_test.mp4")
        project.boosterCostEUR = 5.50
        project.events = [
            TimedHitEvent(timestamp: 5.0, amountEUR: 2.0, cardName: "Holo"),
            TimedHitEvent(timestamp: 12.0, amountEUR: 5.0, cardName: "AR")
        ]

        let s0 = project.snapshot(at: 0.0)
        XCTAssertEqual(s0.totalValueEUR, 0.0, accuracy: 0.001)
        XCTAssertFalse(s0.isProfitable)

        let s6 = project.snapshot(at: 6.0)
        XCTAssertEqual(s6.totalValueEUR, 2.0, accuracy: 0.001)
        XCTAssertFalse(s6.isProfitable)
        XCTAssertEqual(s6.activePopups.count, 1)

        let s12_5 = project.snapshot(at: 12.5)
        XCTAssertEqual(s12_5.totalValueEUR, 7.0, accuracy: 0.001)
        XCTAssertEqual(s12_5.netResultEUR, 1.5, accuracy: 0.001)
        XCTAssertTrue(s12_5.isProfitable)
        XCTAssertEqual(s12_5.progressRatio, 1.0, accuracy: 0.001)
    }

    func testHitTierClassificationAndFrenchFormatting() {
        XCTAssertEqual(HitAnimationTier.from(amountEUR: 0.50), .normal)
        XCTAssertEqual(HitAnimationTier.from(amountEUR: 19.99), .normal)
        XCTAssertEqual(HitAnimationTier.from(amountEUR: 20.00), .bigHit)
        XCTAssertEqual(HitAnimationTier.from(amountEUR: 49.99), .bigHit)
        XCTAssertEqual(HitAnimationTier.from(amountEUR: 50.00), .maxiHit)
        XCTAssertEqual(HitAnimationTier.from(amountEUR: 180.00), .maxiHit)

        XCTAssertEqual(TimedHitEvent(timestamp: 1, amountEUR: 5.0).formattedDelta, "+5 €")
        XCTAssertEqual(TimedHitEvent(timestamp: 1, amountEUR: 0.5).formattedDelta, "+0,50 €")
        XCTAssertEqual(TimedHitEvent(timestamp: 1, amountEUR: 12.5).formattedDelta, "+12,50 €")
    }

    func testZeroBoosterCostProducesFiniteMetrics() {
        var project = InteractiveVideoTimelineProject(sourceVideoFileName: "zero.mp4")
        project.boosterCostEUR = 0
        project.events = [TimedHitEvent(timestamp: 2.0, amountEUR: 10.0)]
        let snap = project.snapshot(at: 3.0)
        XCTAssertTrue(snap.roiPercent.isFinite)
        XCTAssertTrue(snap.progressRatio.isFinite)
        XCTAssertEqual(snap.progressRatio, 1.0, accuracy: 0.001)
    }

    func testRapidTapAntiCollisionSlots() {
        let e1 = TimedHitEvent(timestamp: 10.0, amountEUR: 1.0)
        let e2 = TimedHitEvent(timestamp: 10.3, amountEUR: 2.0)
        let e3 = TimedHitEvent(timestamp: 10.6, amountEUR: 5.0)
        let e4 = TimedHitEvent(timestamp: 15.0, amountEUR: 10.0)
        let all = [e1, e2, e3, e4]

        XCTAssertEqual(InteractiveVideoTimelineProject.popupSlotIndex(for: e1, in: all), 0)
        XCTAssertEqual(InteractiveVideoTimelineProject.popupSlotIndex(for: e2, in: all), 1)
        XCTAssertEqual(InteractiveVideoTimelineProject.popupSlotIndex(for: e3, in: all), 2)
        XCTAssertEqual(InteractiveVideoTimelineProject.popupSlotIndex(for: e4, in: all), 0)
    }

    func testSoundFXSynthesizerBuildsValidRIFFWAV() {
        let gling = HitSoundFXSynthesizer.buildGlingWAVData()
        let maxi = HitSoundFXSynthesizer.buildMaxiHitWAVData()
        XCTAssertGreaterThan(gling.count, 10_000)
        XCTAssertGreaterThan(maxi.count, 30_000)
        XCTAssertEqual(String(data: gling.prefix(4), encoding: .ascii), "RIFF")
        XCTAssertEqual(String(data: maxi.prefix(4), encoding: .ascii), "RIFF")
    }

    func testBoosterPresetMultiBoosterAndTimecodeParser() {
        var project = InteractiveVideoTimelineProject(sourceVideoFileName: "multi.mp4")
        if let preset = BoosterPreset.catalog.first(where: { $0.id == "m1l_jp" }) {
            project.applyBoosterPreset(preset)
        }
        project.boostersCount = 3
        XCTAssertEqual(project.boosterTitle, "Mega Brave JP")
        XCTAssertEqual(project.totalBoosterCostEUR, 10.50, accuracy: 0.001)

        XCTAssertEqual(LiveClipMP4Exporter.parseTimecodeSeconds("14:20"), 860.0)
        XCTAssertEqual(LiveClipMP4Exporter.parseTimecodeSeconds("01:02:05"), 3725.0)
        XCTAssertEqual(LiveClipMP4Exporter.parseTimecodeSeconds("45"), 45.0)

        let cartBelow = LiveBuyerCart(buyerHandle: "@test", items: [LiveBuyerCartItem(cardTitle: "AR", priceEUR: 25.0)])
        XCTAssertEqual(cartBelow.shippingEUR, 3.90, accuracy: 0.001)
        let cartFree = LiveBuyerCart(buyerHandle: "@vip", items: [LiveBuyerCartItem(cardTitle: "SAR", priceEUR: 120.0)])
        XCTAssertEqual(cartFree.shippingEUR, 0.0, accuracy: 0.001)
    }

    func testOAuthPKCEAndSocialEngagementMetrics() {
        let verifier = OAuthPKCEHelper.generateCodeVerifier()
        let challenge = OAuthPKCEHelper.codeChallenge(for: verifier)
        XCTAssertGreaterThanOrEqual(verifier.count, 43)
        XCTAssertFalse(verifier.contains("+"))
        XCTAssertFalse(verifier.contains("/"))
        XCTAssertFalse(verifier.contains("="))
        XCTAssertFalse(challenge.contains("="))

        let metric = SocialRemoteVideoMetric(
            id: "vid1",
            platform: .youtubeShorts,
            title: "Booster ASMR #Shorts",
            publishedAt: Date(),
            views: 2000,
            likes: 180,
            comments: 15,
            shares: 5
        )
        XCTAssertEqual(metric.engagementRatePercent, 10.0, accuracy: 0.01)
    }

    func testProIntelligenceMathEngines() {
        let liqFR = ProIntelligenceMath.liquidityScore(language: .fr, marketQuote: 35.0, condition: .nearMint)
        let liqJP = ProIntelligenceMath.liquidityScore(language: .jp, marketQuote: 3.0, condition: .played)
        XCTAssertGreaterThan(liqFR, liqJP)

        let floorPro = ProIntelligenceMath.vintedFloorPrice(purchasePrice: 20.0, urssafPercent: 12.3, isPersonal: false)
        let floorPerso = ProIntelligenceMath.vintedFloorPrice(purchasePrice: 20.0, urssafPercent: 12.3, isPersonal: true)
        XCTAssertGreaterThan(floorPro, floorPerso)

        let retHigh = ProIntelligenceMath.tiktokRetentionScore(durationSec: 38, firstHitSec: 4.0, hitCount: 5, hasMaxiHit: true)
        let retLow = ProIntelligenceMath.tiktokRetentionScore(durationSec: 90, firstHitSec: 18.0, hitCount: 0, hasMaxiHit: false)
        XCTAssertGreaterThan(retHigh, retLow)

        let prus = ProIntelligenceMath.allocatePRUProrata(boxCostEUR: 100.0, hitValuesEUR: [60.0, 40.0])
        XCTAssertEqual(prus[0], 60.0, accuracy: 0.01)
        XCTAssertEqual(prus[1], 40.0, accuracy: 0.01)
    }

    func testDevinChannelSessionRoutingAndSHA256CacheKey() {
        XCTAssertEqual(DevinCardChannel.allCases.count, 4)
        for ch in DevinCardChannel.allCases {
            XCTAssertFalse(ch.defaultSessionID.isEmpty)
            XCTAssertTrue(ch.sessionWebURL.contains("app.devin.ai/sessions/"))
        }
        let h1 = DevinCardExpertService.sha256Hex(of: Data("cardA".utf8))
        let h2 = DevinCardExpertService.sha256Hex(of: Data("cardA".utf8))
        let h3 = DevinCardExpertService.sha256Hex(of: Data("cardB".utf8))
        XCTAssertEqual(h1, h2)
        XCTAssertNotEqual(h1, h3)
    }

    func testV8RevolutionEngines() {
        // 1. Predictive Command Bar chips
        let chips = PredictiveChipEngine.topChips(pendingParcels: 2, underpricedCount: 3, latestUneditedVideoID: UUID(), preferJapaneseChannel: true)
        XCTAssertEqual(chips.count, 3)

        // 2. Devin Auto-Router (Kana vs FR, Card vs Sealed)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "メガルカリオex", isSealedProduct: false), .jp)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "メガブレイブ", isSealedProduct: true), .sealedJP)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Mega Lucario ex", isSealedProduct: false, forceJapanese: true), .jp)
        XCTAssertEqual(CardLanguage.stored("kr"), .jp)
        XCTAssertEqual(CardLanguage.jp.tcgdexPathCode, "ja")
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Dracaufeu ex 199/165", isSealedProduct: false), .fr)
        XCTAssertEqual(DevinAutoRouter.inferChannel(ocrText: "Display EV08 Étincelles", isSealedProduct: true), .sealedFR)

        // 3. Pinch-to-Zoom column count (1...4)
        XCTAssertEqual(PinchZoomColumnMath.nextColumnCount(current: 3, magnification: 1.3), 2)
        XCTAssertEqual(PinchZoomColumnMath.nextColumnCount(current: 2, magnification: 0.7), 3)
        XCTAssertEqual(PinchZoomColumnMath.nextColumnCount(current: 1, magnification: 1.5), 1)
    }

    func testMultiBoosterEpisodeSplitterCutsStrictlyAtBoosterEnds() {
        // 6 boosters of ~28s each across a 168s video -> should group into 3 clean ~56s episodes
        // cutting STRICTLY at booster boundaries (56.0 and 112.0), never mid-booster!
        let boosterEnds = [28.0, 56.0, 84.0, 112.0, 140.0]
        let episodes = MultiBoosterEpisodeSplitter.computeEpisodes(
            totalDurationSeconds: 168.0,
            boosterEndTimestamps: boosterEnds,
            targetSeconds: 60.0,
            playbackSpeed: 1.0
        )
        XCTAssertEqual(episodes.count, 3)
        XCTAssertEqual(episodes[0].startSeconds, 0.0, accuracy: 0.01)
        XCTAssertEqual(episodes[0].endSeconds, 56.0, accuracy: 0.01)
        XCTAssertEqual(episodes[0].boosterCount, 2)
        XCTAssertEqual(episodes[1].startSeconds, 56.0, accuracy: 0.01)
        XCTAssertEqual(episodes[1].endSeconds, 112.0, accuracy: 0.01)
        XCTAssertEqual(episodes[2].startSeconds, 112.0, accuracy: 0.01)
        XCTAssertEqual(episodes[2].endSeconds, 168.0, accuracy: 0.01)
    }
}
