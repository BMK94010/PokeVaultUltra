import Foundation
import UserNotifications

// MARK: - 1. Crosslisting Vinted + Cardmarket

struct CrosslistDraft: Equatable, Sendable {
    let platform: KardsResalePlatform
    let title: String
    let body: String
    let suggestedPriceEUR: Double
    let estimatedNetEUR: Double
    let conditionCode: String
}

enum CrosslistEngine {
    static func cardmarketConditionCode(from condition: CardCondition) -> String {
        switch condition {
        case .mint: return "MT"
        case .nearMint: return "NM"
        case .excellent: return "EX"
        case .good: return "GD"
        case .lightPlayed: return "LP"
        case .played: return "PL"
        case .poor: return "PO"
        }
    }

    /// Computes a Cardmarket price that preserves the same net payout as a Vinted target price (5% CM fee).
    static func cardmarketPriceMatchingVintedNet(_ vintedPriceEUR: Double) -> Double {
        guard vintedPriceEUR > 0 else { return 0 }
        let raw = vintedPriceEUR / (1.0 - KardsResalePlatform.cardmarket.feePercent / 100.0)
        return ((raw * 100).rounded()) / 100
    }

    static func renderTemplate(
        _ template: VintedUserTemplate,
        item: StockItem,
        priceEUR: Double
    ) -> (title: String, body: String) {
        let replacements: [String: String] = [
            "{nom}": item.name,
            "{serie}": item.setName,
            "{numero}": item.cardNumber ?? "",
            "{langue}": item.language.rawValue.uppercased(),
            "{etat}": item.condition.rawValue,
            "{grade}": [item.gradingCompany?.rawValue, item.gradeValue].compactMap { $0 }.joined(separator: " "),
            "{prix}": String(format: "%.2f €", priceEUR),
            "{cote}": item.marketQuoteUnit > 0 ? String(format: "%.2f €", item.marketQuoteUnit) : "",
            "{sku}": item.resolvedSKU,
            "{hashtags}": template.defaultHashtags
        ]
        var title = template.titlePattern
        var body = template.bodyPattern
        for (k, v) in replacements {
            title = title.replacingOccurrences(of: k, with: v)
            body = body.replacingOccurrences(of: k, with: v)
        }
        title = title.replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if template.platform == .vinted && title.count > 100 {
            title = String(title.prefix(100))
        }
        return (title, body.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func buildDraft(
        for item: StockItem,
        platform: KardsResalePlatform,
        templates: [VintedUserTemplate]
    ) -> CrosslistDraft {
        let baseVinted = item.effectiveVintedPriceEUR > 0
            ? item.effectiveVintedPriceEUR
            : VintedScriptProvider.psychologicalPrice(from: max(item.effectiveValuationUnit, 1.0))
        let price: Double = platform == .vinted ? baseVinted : cardmarketPriceMatchingVintedNet(baseVinted)
        let net: Double = price * (1.0 - platform.feePercent / 100.0)

        let matched = templates.first(where: { $0.platform == platform && matchesRule($0.matchRule, item: item) })
            ?? templates.first(where: { $0.platform == platform })
            ?? VintedUserTemplate(
                name: "Auto",
                platform: platform,
                titlePattern: "{nom} {numero} {serie} ({etat})",
                bodyPattern: "{nom} — {serie} — {etat} — Réf. {sku}"
            )
        let rendered = renderTemplate(matched, item: item, priceEUR: price)
        let cond = platform == .cardmarket ? cardmarketConditionCode(from: item.condition) : item.condition.code
        return CrosslistDraft(
            platform: platform,
            title: rendered.title,
            body: rendered.body,
            suggestedPriceEUR: price,
            estimatedNetEUR: (net * 100).rounded() / 100,
            conditionCode: cond
        )
    }

    static func matchesRule(_ rule: VintedUserTemplate.MatchRule, item: StockItem) -> Bool {
        switch rule {
        case .all: return true
        case .sealed: return item.itemType == .sealedProduct
        case .graded: return item.gradingCompany != nil
        case .korean: return item.language == .kr
        case .rawCard: return item.itemType == .singleCard && item.gradingCompany == nil && item.language != .kr
        case .bundle: return false
        }
    }

    /// Items with quantity == 0 still active on Vinted or Cardmarket (double-sale risk).
    static func crossPlatformDoubleSaleAlerts(items: [StockItem], workspace: WorkspaceScope) -> [(item: StockItem, platforms: [KardsResalePlatform])] {
        items.compactMap { item in
            guard workspace.matches(isPersonal: item.isPersonal), item.quantity == 0 else { return nil }
            var active: [KardsResalePlatform] = []
            if item.vintedStatus?.isActiveOnVinted == true { active.append(.vinted) }
            if item.cardmarketStatus?.isActiveOnVinted == true { active.append(.cardmarket) }
            return active.isEmpty ? nil : (item, active)
        }
    }
}

// MARK: - 2. Lifecycle Engine (J+7 / J+14 / J+21 / J+45)

struct LifecycleRecommendation: Identifiable, Equatable {
    enum ActionKind: String, Equatable {
        case optimizeListing = "Optimiser photo/titre (J+7)"
        case softDiscount5 = "Baisse −5 % (J+14)"
        case relistDiscount10 = "Republier −10 % (J+21)"
        case bundleOrClearance = "Mettre en lot (J+45)"
    }
    let id: UUID
    let itemId: UUID
    let itemName: String
    let ageDays: Int
    let kind: ActionKind
    let currentPriceEUR: Double
    let suggestedPriceEUR: Double
}

enum VintedLifecycleEngine {
    static func evaluate(
        items: [StockItem],
        workspace: WorkspaceScope,
        urssafRatePercent: Double,
        dailyCap: Int,
        now: Date = Date()
    ) -> [LifecycleRecommendation] {
        var recs: [LifecycleRecommendation] = []
        for item in items {
            guard workspace.matches(isPersonal: item.isPersonal),
                  item.quantity > 0,
                  item.vintedStatus == .online else { continue }
            let age = max(0, Calendar.current.dateComponents([.day], from: item.vintedAgeAnchorDate, to: now).day ?? 0)
            let current = item.effectiveVintedPriceEUR
            let floor = VintedOfferAdvisor.evaluate(
                offerEUR: current,
                listPriceEUR: current,
                purchaseEUR: item.purchasePriceUnit,
                urssafRatePercent: urssafRatePercent,
                isPersonal: item.isPersonal
            ).floorEUR

            if age >= 45 {
                let lowered = VintedRelistPlanner.loweredPrice(currentEUR: current, percent: 15, floorEUR: floor)
                recs.append(.init(id: item.id, itemId: item.id, itemName: item.name, ageDays: age, kind: .bundleOrClearance, currentPriceEUR: current, suggestedPriceEUR: lowered))
            } else if age >= 21 {
                let lowered = VintedRelistPlanner.loweredPrice(currentEUR: current, percent: 10, floorEUR: floor)
                recs.append(.init(id: item.id, itemId: item.id, itemName: item.name, ageDays: age, kind: .relistDiscount10, currentPriceEUR: current, suggestedPriceEUR: lowered))
            } else if age >= 14 {
                let lowered = VintedRelistPlanner.loweredPrice(currentEUR: current, percent: 5, floorEUR: floor)
                recs.append(.init(id: item.id, itemId: item.id, itemName: item.name, ageDays: age, kind: .softDiscount5, currentPriceEUR: current, suggestedPriceEUR: lowered))
            } else if age >= 7 && item.vintedFavoritesCount == 0 {
                recs.append(.init(id: item.id, itemId: item.id, itemName: item.name, ageDays: age, kind: .optimizeListing, currentPriceEUR: current, suggestedPriceEUR: current))
            }
        }
        return Array(recs.sorted { $0.ageDays > $1.ageDays }.prefix(max(1, dailyCap)))
    }
}

// MARK: - 3. Multi-Turn Negotiation Engine

struct MultiTurnNegotiationResult: Equatable, Sendable {
    let round: Int
    let decision: VintedOfferVerdict.Decision
    let counterEUR: Double?
    let floorEUR: Double
    let netProfitEUR: Double
    let replyFR: String
    let replyEN: String
}

enum VintedNegotiationEngine {
    static func evaluate(
        offerEUR: Double,
        listPriceEUR: Double,
        purchaseEUR: Double,
        round: Int,
        profile: VintedNegotiationProfile,
        urssafRatePercent: Double,
        isPersonal: Bool
    ) -> MultiTurnNegotiationResult {
        let base = VintedOfferAdvisor.evaluate(
            offerEUR: offerEUR,
            listPriceEUR: listPriceEUR,
            purchaseEUR: purchaseEUR,
            supplyCostEUR: profile.supplyCostEUR,
            urssafRatePercent: profile.includeUrssaf ? urssafRatePercent : 0,
            isPersonal: isPersonal,
            minMarginEUR: profile.minMarginEUR,
            minMarginPercent: profile.minMarginPercent,
            minRatioOfList: profile.tier2CounterRatio
        )
        let floor = base.floorEUR
        let autoAcceptMin = max(floor, listPriceEUR * profile.autoAcceptRatio)

        if offerEUR >= autoAcceptMin {
            return MultiTurnNegotiationResult(
                round: round,
                decision: .accept,
                counterEUR: nil,
                floorEUR: floor,
                netProfitEUR: base.netProfitEUR,
                replyFR: "Bonjour ! Merci pour votre offre à \(offerEUR.formattedEUR()), j'accepte avec plaisir. Envoi soigné sous sleeve + toploader dès validation !",
                replyEN: "Hi! Thanks for your offer at \(offerEUR.formattedEUR()), I gladly accept. Carefully shipped in sleeve + toploader!"
            )
        }

        let targetRatio = round <= 1 ? profile.tier1CounterRatio : profile.tier2CounterRatio
        let proposed = max(floor, VintedScriptProvider.psychologicalPrice(from: listPriceEUR * targetRatio))

        if offerEUR >= floor * 0.72 && proposed > offerEUR {
            let finalCounter = (proposed * 100).rounded() / 100
            let fr = round <= 1
                ? "Bonjour ! Merci pour votre intérêt. Je ne peux pas descendre si bas, mais je peux faire un effort à \(finalCounter.formattedEUR()) avec envoi protégé rapide."
                : "Bonjour ! Je peux descendre au maximum à \(finalCounter.formattedEUR()) (dernier prix ferme). Dites-moi si ça vous convient !"
            let en = round <= 1
                ? "Hi! Thanks for your offer. I can't go that low, but I can do \(finalCounter.formattedEUR()) with fast protected shipping."
                : "Hi! My absolute best price is \(finalCounter.formattedEUR()). Let me know if that works for you!"
            return MultiTurnNegotiationResult(
                round: round,
                decision: .counter,
                counterEUR: finalCounter,
                floorEUR: floor,
                netProfitEUR: base.netProfitEUR,
                replyFR: fr,
                replyEN: en
            )
        }

        return MultiTurnNegotiationResult(
            round: round,
            decision: .decline,
            counterEUR: nil,
            floorEUR: floor,
            netProfitEUR: base.netProfitEUR,
            replyFR: "Bonjour, merci pour votre message mais cette offre est trop basse par rapport à la cote de la carte. Je préfère décliner, bonne recherche !",
            replyEN: "Hi, thanks for reaching out, however this offer is too low compared to market value. I'll have to pass, good luck!"
        )
    }
}

// MARK: - 4. Publication & Relist Scheduler

enum VintedSchedulerEngine {
    static func nextMatchingDate(for rule: VintedRelistScheduleRule, from now: Date = Date()) -> Date {
        let cal = Calendar.current
        let allowed = Set(rule.weekdays.isEmpty ? [1, 4, 6] : rule.weekdays)
        for dayOffset in 0..<14 {
            guard let candidateDay = cal.date(byAdding: .day, value: dayOffset, to: now) else { continue }
            let weekday = cal.component(.weekday, from: candidateDay)
            guard allowed.contains(weekday) else { continue }
            var comps = cal.dateComponents([.year, .month, .day], from: candidateDay)
            comps.hour = rule.hour
            comps.minute = rule.minute
            if let dt = cal.date(from: comps), dt > now {
                return dt
            }
        }
        return cal.date(byAdding: .day, value: 1, to: now) ?? now
    }

    static func schedulePublishNotification(itemId: UUID, itemName: String, at date: Date) {
        guard date > Date() else { return }
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            let content = UNMutableNotificationContent()
            content.title = "KARDS · Publication programmée"
            content.body = "C'est l'heure de publier « \(itemName) » sur Vinted / Cardmarket."
            content.sound = .default
            content.userInfo = ["deepLink": "pokevault://vinted/publish/\(itemId.uuidString)"]
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let req = UNNotificationRequest(identifier: "kards.vinted.pub.\(itemId.uuidString)", content: content, trigger: trigger)
            center.add(req)
        }
    }
}
