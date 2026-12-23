import XCTest

final class PersistenceAndEntitlementTests: XCTestCase {
    func testOldJSONMissingFieldsDecodes() throws {
        let raw = Data(#"{"goals":[{"name":"old","records":[{"day":"2026-11-01","amountCents":10}]}]}"#.utf8)
        let data = try JSONDecoder().decode(AppData.self, from: raw)
        XCTAssertEqual(data.goals[0].wheel, WheelConfig())
        XCTAssertEqual(data.goals[0].records[0].spunCents, 10)
        XCTAssertFalse(data.goals[0].records[0].isSaved)
        XCTAssertFalse(data.goals[0].records[0].isMakeup)
        XCTAssertEqual(data.reminderMinute, 1200)
        XCTAssertTrue(data.makeupUsage.isEmpty)
        XCTAssertFalse(data.entitlement.purchasedPro)
        XCTAssertEqual(data.entitlement.trialDays, 30)
        XCTAssertTrue(data.firstPaywallShown)
        XCTAssertTrue(data.widgetPrivacy)
        XCTAssertTrue(data.goals[0].wheel.lowPressure)
    }
    func testEmptyGoalsMigrateToDefault() throws {
        let data = try JSONDecoder().decode(AppData.self, from: Data(#"{"goals":[]}"#.utf8))
        XCTAssertEqual(data.goals.count, 1)
    }
    func testStoreRoundTripAndCorruptionNeverOverwrites() throws {
        let suite = "spinsave.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var data = AppData()
        data.goals[0].records = [DayRecord(day: "2026-11-01", amountCents: 23650, isSaved: true)]
        data.makeupUsage = ["2026-11": 2]
        try Store.save(data, to: defaults)
        let decoded = try Store.load(from: defaults)
        XCTAssertEqual(decoded.goals, data.goals)
        XCTAssertEqual(decoded.makeupUsage, data.makeupUsage)
        let corrupt = Data("bad-json".utf8)
        defaults.set(corrupt, forKey: Store.key)
        XCTAssertThrowsError(try Store.load(from: defaults))
        XCTAssertEqual(defaults.data(forKey: Store.key), corrupt)
    }
    func testUnknownSchemaAndDuplicateDaysAreRejected() throws {
        let suite = "spinsave.tests." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        var data = AppData(); data.version = 2
        try Store.save(data, to: defaults)
        XCTAssertThrowsError(try Store.load(from: defaults))
        data.version = 1
        data.goals[0].records = Array(repeating: DayRecord(day: "2026-11-01", amountCents: 100), count: 2)
        try Store.save(data, to: defaults)
        XCTAssertThrowsError(try Store.load(from: defaults))
    }
    func testLegacyDataWithoutTrialDaysRetainsExactThirtyDayBoundary() throws {
        let raw = Data(#"{"firstOpen":0,"proStartedAt":0,"purchasedPro":false}"#.utf8)
        let e = try JSONDecoder().decode(Entitlement.self, from: raw)
        let start = Date(timeIntervalSinceReferenceDate: 0)
        XCTAssertEqual(e.trialDays, 30)
        XCTAssertTrue(e.hasPro(at: start))
        XCTAssertEqual(e.remainingDays(at: start), 30)
        XCTAssertTrue(e.isPremium(at: e.trialEnd.addingTimeInterval(-1)))
        XCTAssertEqual(e.remainingDays(at: e.trialEnd.addingTimeInterval(-1)), 1)
        XCTAssertFalse(e.isPremium(at: e.trialEnd))
        XCTAssertEqual(e.remainingDays(at: e.trialEnd), 0)
        XCTAssertTrue(e.isPremium(at: start.addingTimeInterval(-1)))
        XCTAssertFalse(e.isPremium(at: start.addingTimeInterval(-601)))
    }
    func testNewInstallHasNoTimedPremiumAndRoundTrips() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        var entitlement = Entitlement(firstOpen: now)
        XCTAssertFalse(entitlement.hasPro(at: now))
        XCTAssertFalse(entitlement.hasPro(at: now.addingTimeInterval(-1)))
        XCTAssertEqual(entitlement.remainingDays(at: now), 0)
        XCTAssertEqual(entitlement.trialEnd, now)
        let decoded = try JSONDecoder().decode(Entitlement.self, from: JSONEncoder().encode(entitlement))
        XCTAssertEqual(decoded.trialDays, 0)
        entitlement.purchasedPro = true
        XCTAssertTrue(entitlement.hasPro(at: now))
    }
    func testRestoringLegacyTransactionUsesEarliestDateAndNeverRestartsAccess() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var e = Entitlement(firstOpen: start)
        e.restoreLegacyTrial(purchasedAt: start.addingTimeInterval(10 * 86400))
        XCTAssertEqual(e.trialStart, start)
        e.restoreLegacyTrial(purchasedAt: start.addingTimeInterval(-20 * 86400))
        e.restoreLegacyTrial(purchasedAt: start.addingTimeInterval(5 * 86400))
        XCTAssertEqual(e.trialDays, 30)
        XCTAssertEqual(e.remainingDays(at: start), 10)
        e.purchasedPro = true
        XCTAssertTrue(e.hasPro(at: start.addingTimeInterval(100 * 86400)))
        e.purchasedPro = false
        XCTAssertFalse(e.hasPro(at: start.addingTimeInterval(100 * 86400)))
    }
    func testLegacyFreePeriodUserKeepsGraceFromFirstPaidLaunch() throws {
        let old = Data(#"{"firstOpen":0,"purchasedPro":false}"#.utf8)
        var e = try JSONDecoder().decode(Entitlement.self, from: old)
        let installed = e.firstOpen
        let paidStart = installed.addingTimeInterval(60 * 86400)
        XCTAssertNil(e.proStartedAt)
        XCTAssertFalse(e.isPremium(at: paidStart))
        e.proStartedAt = paidStart
        XCTAssertEqual(e.trialStart, paidStart)
        XCTAssertTrue(e.isPremium(at: paidStart))
        XCTAssertEqual(e.remainingDays(at: paidStart), 30)
        XCTAssertFalse(e.isPremium(at: paidStart.addingTimeInterval(30 * 86400)))
    }

    func testFreeHistoryAndGoalLimitsPreserveExistingGoals() throws {
        let now = try XCTUnwrap(DayKey.date("2026-11-29"))
        var data = AppData()
        let previousGoal = Goal(name: "Existing")
        data.goals.append(previousGoal)
        data.selectedGoalID = previousGoal.id
        XCTAssertFalse(data.canAddGoal(at: now))
        XCTAssertEqual(data.selectedGoal, previousGoal)
        XCTAssertTrue(data.canViewDay(DayKey.key(DayKey.adding(-29, to: now)), at: now))
        XCTAssertFalse(data.canViewDay(DayKey.key(DayKey.adding(-30, to: now)), at: now))
        data.entitlement.purchasedPro = true
        XCTAssertTrue(data.canAddGoal(at: now))
        XCTAssertTrue(data.canViewDay("2024-01-01", at: now))
    }

    func testSamplesAreIndependentAndPersistedWithWidgetAccess() throws {
        let now = try XCTUnwrap(DayKey.date("2026-11-29"))
        var data = AppData()
        XCTAssertTrue(data.consumeSample(.history))
        XCTAssertFalse(data.consumeSample(.history))
        XCTAssertTrue(data.consumeSample(.mediumWidget))
        XCTAssertFalse(data.hasSampled(.csvExport))
        XCTAssertFalse(data.hasSampled(.lockScreenWidget))
        data.widgetSamples[PremiumFeature.mediumWidget.rawValue] = SavingsWidgetSnapshot(goal: data.selectedGoal, at: now)
        data.goals[0].records.append(DayRecord(day: DayKey.key(now), amountCents: 300, isSaved: true))
        data.firstPaywallShown = true
        let decoded = try JSONDecoder().decode(AppData.self, from: JSONEncoder().encode(data))
        XCTAssertTrue(decoded.hasSampled(.history))
        XCTAssertFalse(decoded.hasSampled(.csvExport))
        XCTAssertEqual(decoded.widgetSample(.mediumWidget, at: now)?.total, 0)
        XCTAssertEqual(SaveCore.total(decoded.selectedGoal.records), 300)
        XCTAssertNil(decoded.widgetSample(.lockScreenWidget, at: now))
        XCTAssertNil(decoded.widgetSample(.mediumWidget, at: DayKey.adding(1, to: now)))
        XCTAssertTrue(decoded.firstPaywallShown)
    }
}
