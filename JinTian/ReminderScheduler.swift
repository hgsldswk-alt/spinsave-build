import Foundation
import UserNotifications

enum ReminderScheduler {
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func extraMinute(for minute: Int) -> Int { minute >= 60 ? minute - 60 : minute + 60 }

    static func nextExtraReminder(data: AppData, now: Date) -> Date? {
        let minute = extraMinute(for: data.reminderMinute)
        let today = DayKey.key(now)
        if let fire = fireTime(on: now, minute: minute), fire > now,
           !data.selectedGoal.records.contains(where: { $0.day == today }) {
            return fire
        }
        return fireTime(on: DayKey.adding(1, to: now), minute: minute)
    }

    private static func fireTime(on day: Date, minute: Int) -> Date? {
        let calendar = DayKey.calendar
        return calendar.date(bySettingHour: minute / 60, minute: minute % 60, second: 0, of: day)
    }

    static func reschedule(data: AppData, now: Date) async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: pending.filter { $0.identifier.hasPrefix("spinsave-") }.map(\.identifier))
        guard data.reminderEnabled || data.extraReminderEnabled || data.extraReminderSampleDate != nil else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let calendar = DayKey.calendar
        for offset in 0..<30 {
            let date = DayKey.adding(offset, to: now)
            let key = DayKey.key(date)
            if data.selectedGoal.records.contains(where: { $0.day == key }) { continue }
            if data.reminderEnabled, let fire = fireTime(on: date, minute: data.reminderMinute), fire > now {
                await schedule(center: center, at: fire, id: "spinsave-" + key, calendar: calendar)
            }
            let sample = data.extraReminderSampleDate.flatMap { DayKey.key($0) == key ? $0 : nil }
            let extra = fireTime(on: date, minute: extraMinute(for: data.reminderMinute))
            if data.extraReminderEnabled, let extra, extra > now, data.entitlement.hasPro(at: extra) {
                await schedule(center: center, at: extra, id: "spinsave-extra-" + key, calendar: calendar)
            } else if let sample, sample > now {
                await schedule(center: center, at: sample, id: "spinsave-extra-" + key, calendar: calendar)
            }
        }
    }

    private static func schedule(center: UNUserNotificationCenter, at date: Date, id: String, calendar: Calendar) async {
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .timeZone], from: date)
        let content = UNMutableNotificationContent()
        content.title = L.t("今天存多少")
        content.body = L.t("今天还没转哦，给自己的小目标存一点。")
        content.sound = .default
        try? await center.add(UNNotificationRequest(identifier: id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)))
    }
}
