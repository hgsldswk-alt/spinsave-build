import Foundation

enum PremiumFeature: String {
    case history, statistics, annualReport, csvExport, theme, mediumWidget, lockScreenWidget, extraReminder, makeup
}

struct SavingsWidgetSnapshot: Codable {
    let day: String
    let goalName: String
    let targetCents: Int?
    let today: DayRecord?
    let streak: Int
    let total: Int
    var challengeLeft: Int?

    init(goal: Goal, at date: Date) {
        let day = DayKey.key(date)
        self.day = day
        goalName = L.goalName(goal)
        targetCents = goal.hasTarget ? goal.targetCents : nil
        today = goal.records.first { $0.day == day && !$0.isDeleted }
        streak = SaveCore.streak(goal.records, today: date)
        total = SaveCore.total(goal.records)
        challengeLeft = goal.challenge.map { $0.remaining(goal.records).count }
    }

    var challengeText: String? {
        guard let challengeLeft else { return nil }
        return challengeLeft == 0 ? L.t("挑战完成！") : L.f("剩 %@ 格", String(challengeLeft))
    }

    var progress: Double? {
        guard let targetCents, targetCents > 0 else { return nil }
        return min(1, Double(total) / Double(targetCents))
    }
}

struct AppData: Codable {
    var version: Int = 1
    var goals: [Goal] = [Goal()]
    var selectedGoalID: UUID?
    var makeupUsage: [String: Int] = [:]
    var entitlement = Entitlement()
    var reminderEnabled = false
    var widgetPrivacy = true
    var reminderMinute = 20 * 60
    var firstPaywallShown = false
    var sampledFeatures: Set<String> = []
    var widgetSamples: [String: SavingsWidgetSnapshot] = [:]
    var extraReminderEnabled = false
    var extraReminderSampleDate: Date?
    var launchCount = 0
    var reviewedVersion: String?
    var onboarded = false
    init() {}
    enum CodingKeys: String, CodingKey {
        case version, goals, selectedGoalID, makeupUsage, entitlement, reminderEnabled, reminderMinute
        case firstPaywallShown, sampledFeatures, widgetSamples, extraReminderEnabled, extraReminderSampleDate
        case launchCount, reviewedVersion, widgetPrivacy, onboarded
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? 1
        goals = try c.decodeIfPresent([Goal].self, forKey: .goals) ?? [Goal()]
        if goals.isEmpty { goals = [Goal()] }
        onboarded = try c.decodeIfPresent(Bool.self, forKey: .onboarded) ?? goals.contains { !$0.records.isEmpty }
        selectedGoalID = try c.decodeIfPresent(UUID.self, forKey: .selectedGoalID)
        makeupUsage = try c.decodeIfPresent([String: Int].self, forKey: .makeupUsage) ?? [:]
        entitlement = try c.decodeIfPresent(Entitlement.self, forKey: .entitlement) ?? Entitlement(trialDays: Entitlement.legacyTrialDays)
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? false
        widgetPrivacy = try c.decodeIfPresent(Bool.self, forKey: .widgetPrivacy) ?? true
        reminderMinute = min(1439, max(0, try c.decodeIfPresent(Int.self, forKey: .reminderMinute) ?? 1200))
        firstPaywallShown = try c.decodeIfPresent(Bool.self, forKey: .firstPaywallShown) ?? true
        sampledFeatures = try c.decodeIfPresent(Set<String>.self, forKey: .sampledFeatures) ?? []
        widgetSamples = try c.decodeIfPresent([String: SavingsWidgetSnapshot].self, forKey: .widgetSamples) ?? [:]
        extraReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .extraReminderEnabled) ?? false
        extraReminderSampleDate = try c.decodeIfPresent(Date.self, forKey: .extraReminderSampleDate)
        launchCount = try c.decodeIfPresent(Int.self, forKey: .launchCount) ?? 0
        reviewedVersion = try c.decodeIfPresent(String.self, forKey: .reviewedVersion)
    }
    var selectedGoal: Goal { goals.first { $0.id == selectedGoalID } ?? goals[0] }

    static let freeGoalLimit = 1
    static let freeHistoryDays = 30

    func canAddGoal(at date: Date) -> Bool {
        goals.count < Self.freeGoalLimit || entitlement.hasPro(at: date)
    }

    func canViewDay(_ day: String, at date: Date) -> Bool {
        entitlement.hasPro(at: date) || day >= DayKey.key(DayKey.adding(1 - Self.freeHistoryDays, to: date))
    }

    func hasSampled(_ feature: PremiumFeature) -> Bool { sampledFeatures.contains(feature.rawValue) }

    @discardableResult
    mutating func consumeSample(_ feature: PremiumFeature) -> Bool {
        sampledFeatures.insert(feature.rawValue).inserted
    }

    func widgetSample(_ feature: PremiumFeature, at date: Date) -> SavingsWidgetSnapshot? {
        guard let snapshot = widgetSamples[feature.rawValue], snapshot.day == DayKey.key(date) else { return nil }
        return snapshot
    }

    @discardableResult
    mutating func startGoalPlan(targetCents: Int, days: Int, today: Date,
                                calendar: Calendar = DayKey.calendar) -> Bool {
        guard (1...36500).contains(days),
              let wheel = SaveCore.centeredRange(remainingCents: targetCents, days: days,
                                                 theme: selectedGoal.wheel.theme),
              let deadline = calendar.date(byAdding: .day, value: days - 1, to: calendar.startOfDay(for: today)),
              (1...9999).contains(calendar.component(.year, from: deadline)) else { return false }
        let index = goals.firstIndex { $0.id == selectedGoal.id } ?? 0
        goals[index].targetCents = targetCents
        goals[index].deadline = deadline
        goals[index].wheel = wheel
        onboarded = true
        return true
    }

    mutating func startCasualSaving() {
        let index = goals.firstIndex { $0.id == selectedGoal.id } ?? 0
        goals[index].targetCents = 0
        goals[index].deadline = nil
        goals[index].wheel = WheelConfig(minimumCents: 100 * Money.scale(), maximumCents: 2000 * Money.scale(),
                                         integersOnly: true, lowPressure: selectedGoal.wheel.lowPressure,
                                         theme: selectedGoal.wheel.theme)
        onboarded = true
    }
}

enum Store {
    static var groupID: String {
        Bundle.main.object(forInfoDictionaryKey: "JinTianAppGroup") as? String ?? "group.com.hgsldswk.spinsave"
    }
    static var defaults: UserDefaults { UserDefaults(suiteName: groupID) ?? .standard }
    static let key = "spinsave.data.v1"
    static func load(from defaults: UserDefaults = defaults) throws -> AppData {
        guard let raw = defaults.data(forKey: key) else { return AppData() }
        let data = try JSONDecoder().decode(AppData.self, from: raw)
        guard data.version == 1, Set(data.goals.map(\.id)).count == data.goals.count,
              data.goals.allSatisfy({ goal in
                  goal.wheel.isValid && (0...Money.limit).contains(goal.targetCents) &&
                  Set(goal.records.map(\.day)).count == goal.records.count &&
                  goal.records.allSatisfy { DayKey.date($0.day) != nil && (0...Money.limit).contains($0.amountCents) && (0...Money.limit).contains($0.spunCents) }
              }) else { throw CocoaError(.coderReadCorrupt) }
        return data
    }
    static func save(_ data: AppData, to defaults: UserDefaults = defaults) throws {
        defaults.set(try JSONEncoder().encode(data), forKey: key)
    }
}
