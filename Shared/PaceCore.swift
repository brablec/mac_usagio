import Foundation

/// Kdy se týdenní limit resetuje (den v týdnu + čas).
struct ResetSchedule: Equatable {
    /// Calendar weekday: 1 = neděle, 2 = pondělí … 7 = sobota
    var weekday: Int
    var hour: Int
    var minute: Int

    static let `default` = ResetSchedule(weekday: 7, hour: 2, minute: 0)
}

/// Výpočet optimálního (lineárního) čerpání v aktuálním týdenním okně.
struct PaceSnapshot {
    let now: Date
    let lastReset: Date
    let nextReset: Date
    let schedule: ResetSchedule

    init(schedule: ResetSchedule, now: Date = .now, calendar: Calendar = .current) {
        self.now = now
        self.schedule = schedule
        let match = DateComponents(hour: schedule.hour, minute: schedule.minute, weekday: schedule.weekday)
        let next = calendar.nextDate(after: now, matching: match, matchingPolicy: .nextTime, direction: .forward)
            ?? now.addingTimeInterval(7 * 86_400)
        let last = calendar.nextDate(after: next.addingTimeInterval(-1), matching: match, matchingPolicy: .nextTime, direction: .backward)
            ?? next.addingTimeInterval(-7 * 86_400)
        self.nextReset = next
        self.lastReset = last
    }

    /// 0…1 – kolik okna uplynulo = kolik by mělo být optimálně vyčerpáno.
    var fraction: Double {
        let total = nextReset.timeIntervalSince(lastReset)
        guard total > 0 else { return 0 }
        return min(max(now.timeIntervalSince(lastReset) / total, 0), 1)
    }

    var percentText: String { "\(Int((fraction * 100).rounded(.down))) %" }

    var percentPrecise: String {
        String(format: "%.1f %%", fraction * 100).replacingOccurrences(of: ".", with: ",")
    }

    /// Kolik % limitu připadá na jeden den.
    var dailyBudget: Double { 100.0 / (nextReset.timeIntervalSince(lastReset) / 86_400) }

    var remainingText: String { Self.duration(nextReset.timeIntervalSince(now)) }

    var resetLabel: String {
        "\(Self.weekdayShort(schedule.weekday)) \(schedule.hour):\(String(format: "%02d", schedule.minute))"
    }

    /// Začátky jednotlivých dní okna (pro popisky v týdenním pruhu), jako zlomek 0…1.
    var dayMarks: [(fraction: Double, label: String)] {
        let total = nextReset.timeIntervalSince(lastReset)
        var cal = Calendar.current
        cal.locale = Locale(identifier: "cs_CZ")
        var result: [(Double, String)] = []
        var day = cal.startOfDay(for: lastReset)
        while day < nextReset {
            let start = max(day, lastReset)
            let f = start.timeIntervalSince(lastReset) / total
            if f < 0.96 {
                result.append((f, Self.weekdayShort(cal.component(.weekday, from: day))))
            }
            guard let n = cal.date(byAdding: .day, value: 1, to: day) else { break }
            day = n
        }
        return result
    }

    static func weekdayShort(_ wd: Int) -> String {
        ["Ne", "Po", "Út", "St", "Čt", "Pá", "So"][(wd - 1 + 7) % 7]
    }

    static func weekdayLong(_ wd: Int) -> String {
        ["Neděle", "Pondělí", "Úterý", "Středa", "Čtvrtek", "Pátek", "Sobota"][(wd - 1 + 7) % 7]
    }

    static func duration(_ seconds: TimeInterval) -> String {
        let mins = max(Int(seconds / 60), 0)
        let d = mins / 1440, h = (mins % 1440) / 60, m = mins % 60
        if d > 0 { return "\(d) d \(h) h" }
        if h > 0 { return "\(h) h \(m) min" }
        return "\(m) min"
    }
}
