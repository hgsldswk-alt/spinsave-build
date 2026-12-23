import Foundation

struct Entitlement: Codable, Equatable {
    var firstOpen: Date
    var trialClaimedAt: Date?
    var purchasedPro: Bool
    var proStartedAt: Date?
    static let legacyTrialDays = 30
    var trialDays: Int

    init(firstOpen: Date = Date(), trialClaimedAt: Date? = nil, purchasedPro: Bool = false,
         proStartedAt: Date? = nil, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.proStartedAt = proStartedAt
        self.trialDays = trialDays
    }
    enum CodingKeys: String, CodingKey { case firstOpen, trialClaimedAt, purchasedPro, proStartedAt, trialDays }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try c.decodeIfPresent(Date.self, forKey: .firstOpen) ?? Date()
        trialClaimedAt = try c.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try c.decodeIfPresent(Bool.self, forKey: .purchasedPro) ?? false
        proStartedAt = try c.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialDays = try c.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }
    var trialStart: Date {
        if let claimed = trialClaimedAt { return min(firstOpen, claimed) }
        return max(firstOpen, proStartedAt ?? .distantPast)
    }
    mutating func restoreLegacyTrial(purchasedAt date: Date) {
        trialClaimedAt = min(trialClaimedAt ?? date, date)
        trialDays = Self.legacyTrialDays
    }

    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * 86400) }
    func isPremium(at now: Date) -> Bool {
        purchasedPro || (trialDays > 0 && now.addingTimeInterval(600) >= trialStart && now < trialEnd)
    }
    func remainingDays(at now: Date) -> Int {
        let days = ceil(trialEnd.timeIntervalSince(now) / 86400)
        return Int(max(0, min(Double(trialDays), days)))
    }
}
