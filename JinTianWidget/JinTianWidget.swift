import WidgetKit
import SwiftUI

struct SavingsEntry: TimelineEntry {
    var date: Date
    var data: AppData
    func status(for snapshot: SavingsWidgetSnapshot) -> String {
        guard let today = snapshot.today else { return L.t("今天还没转") }
        let label = today.isSaved ? L.t("今天已存") : L.t("今天存")
        return data.widgetPrivacy ? label + " · •••" : label + " " + Money.string(today.amountCents)
    }
}

struct SavingsProvider: TimelineProvider {
    func placeholder(in context: Context) -> SavingsEntry { SavingsEntry(date: Date(), data: AppData()) }
    func getSnapshot(in context: Context, completion: @escaping (SavingsEntry) -> Void) {
        completion(SavingsEntry(date: Date(), data: (try? Store.load()) ?? AppData()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<SavingsEntry>) -> Void) {
        let now = Date(), data = (try? Store.load()) ?? AppData()
        let midnight = DayKey.calendar.startOfDay(for: DayKey.adding(1, to: now))
        var dates = [now, midnight]
        if !Launch.isFree && !data.entitlement.purchasedPro && data.entitlement.trialEnd > now && data.entitlement.trialEnd < midnight {
            dates.append(data.entitlement.trialEnd)
        }
        let entries = dates.sorted().map { SavingsEntry(date: $0, data: data) }
        completion(Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(60))))
    }
}

struct SavingsWidgetView: View {
    var entry: SavingsEntry
    @Environment(\.widgetFamily) private var family
    private var premiumFeature: PremiumFeature? {
        switch family {
        case .systemSmall: return nil
        case .systemMedium: return .mediumWidget
        default: return .lockScreenWidget
        }
    }
    private var snapshot: SavingsWidgetSnapshot? {
        if let premiumFeature, !entry.data.entitlement.hasPro(at: entry.date) {
            return entry.data.widgetSample(premiumFeature, at: entry.date)
        }
        return SavingsWidgetSnapshot(goal: entry.data.selectedGoal, at: entry.date)
    }
    var body: some View {
        let snapshot = self.snapshot
        Group {
            if let snapshot {
                contents(for: snapshot)
            } else {
                if family == .accessoryCircular {
                    VStack { Image(systemName: "lock"); Text(L.t("高级版")).font(.caption2) }
                        .accessibilityLabel(L.t("解锁高级版使用小组件"))
                } else {
                    Label(L.t("解锁高级版使用小组件"), systemImage: "lock.fill").font(.caption)
                }
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(snapshot == nil ? premiumFeature.flatMap { URL(string: "spinsave://widgets/" + $0.rawValue) } : nil)
    }

    @ViewBuilder
    private func contents(for snapshot: SavingsWidgetSnapshot) -> some View {
        let streak = snapshot.streak
        let status = entry.status(for: snapshot)
        switch family {
        case .accessoryInline:
            Text(status + " · " + L.f("连续 %@ 天", String(streak)))
        case .accessoryCircular:
            if let progress = snapshot.progress {
                Gauge(value: progress) {
                    Image(systemName: "leaf.fill")
                } currentValueLabel: { Text(String(streak)) }
                    .gaugeStyle(.accessoryCircular)
                    .accessibilityLabel(L.f("连续 %@ 天", String(streak)))
            } else {
                VStack { Image(systemName: "leaf.fill"); Text(String(streak)) }
                    .accessibilityLabel(L.f("连续 %@ 天", String(streak)))
            }
        case .accessoryRectangular:
            VStack(alignment: .leading) {
                Text(status).font(.headline)
                Text([L.f("连续 %@ 天", String(streak)), snapshot.challengeText].compactMap { $0 }.joined(separator: " · ")).font(.caption)
                if let progress = snapshot.progress { ProgressView(value: progress) }
            }
        default:
            HStack(spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Label(L.t("今天存多少"), systemImage: "leaf.fill").font(.caption).foregroundStyle(.secondary)
                    Text(status).font(.headline).minimumScaleFactor(0.7).lineLimit(2)
                    Text(L.f("连续 %@ 天", String(streak))).font(.caption)
                    if let progress = snapshot.progress { ProgressView(value: progress).tint(.green) }
                }
                if family == .systemMedium {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(snapshot.goalName).font(.headline)
                        Text(entry.data.widgetPrivacy ? L.t("金额已隐藏") : Money.string(snapshot.total)).font(.title3.bold())
                        if let target = snapshot.targetCents, let progress = snapshot.progress {
                            Text(entry.data.widgetPrivacy ? L.f("目标已完成 %@", String(Int(progress * 100)) + "%") :
                                L.f("目标 %@", Money.string(target))).font(.caption).foregroundStyle(.secondary)
                        }
                        if let challenge = snapshot.challengeText {
                            Text(challenge).font(.caption.bold()).foregroundStyle(.green)
                        }
                    }
                }
            }
        }
    }
}

@main
struct JinTianWidget: Widget {
    let kind = "JinTianWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SavingsProvider()) { SavingsWidgetView(entry: $0) }
            .configurationDisplayName(L.t("今天存多少"))
            .description(L.t("今天的金额、连续天数和目标进度。"))
            .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
