import AppIntents
import SwiftUI
import WidgetKit
import notify

// MARK: - Configuration (right-click widget → Edit “Usagio”)

enum ResetWeekday: Int, AppEnum {
    case monday = 2, tuesday = 3, wednesday = 4, thursday = 5, friday = 6, saturday = 7, sunday = 1

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Day" }
    static var caseDisplayRepresentations: [ResetWeekday: DisplayRepresentation] {
        [
            .monday: "Monday", .tuesday: "Tuesday", .wednesday: "Wednesday", .thursday: "Thursday",
            .friday: "Friday", .saturday: "Saturday", .sunday: "Sunday",
        ]
    }
}

struct PaceConfigIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "Limit reset" }
    static var description: IntentDescription { "When your weekly Claude limit resets." }

    @Parameter(title: "Reset day", default: .saturday)
    var weekday: ResetWeekday

    @Parameter(title: "Hour", default: 2, inclusiveRange: (0, 23))
    var hour: Int

    @Parameter(title: "Minute", default: 0, inclusiveRange: (0, 59))
    var minute: Int

    var schedule: ResetSchedule {
        ResetSchedule(weekday: weekday.rawValue, hour: min(max(hour, 0), 23), minute: min(max(minute, 0), 59))
    }
}

// MARK: - Refresh button

struct RefreshUsageIntent: AppIntent {
    static var title: LocalizedStringResource { "Refresh usage" }
    static var isDiscoverable: Bool { false }

    func perform() async throws -> some IntentResult {
        let before = UsageStore.load()?.fetchedAt
        notify_post(UsageStore.refreshNotification)
        // Wait for the app to fetch fresh data (max ~6 s), then the widget redraws.
        for _ in 0..<30 {
            try? await Task.sleep(nanoseconds: 200_000_000)
            if let now = UsageStore.load()?.fetchedAt, now != before { break }
        }
        return .result()
    }
}

struct RefreshButton: View {
    var size: CGFloat = 11
    var body: some View {
        Button(intent: RefreshUsageIntent()) {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white.opacity(0.7))
                .padding(4)
                .background(Circle().fill(Color.white.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .help("Refresh usage")
    }
}

// MARK: - Timeline

struct PaceEntry: TimelineEntry {
    let date: Date
    let snapshot: PaceSnapshot
    let usage: UsageData?
}

struct PaceProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PaceEntry {
        PaceEntry(date: .now, snapshot: PaceSnapshot(schedule: .default), usage: nil)
    }

    func snapshot(for configuration: PaceConfigIntent, in context: Context) async -> PaceEntry {
        PaceEntry(date: .now, snapshot: PaceSnapshot(schedule: configuration.schedule), usage: UsageStore.load())
    }

    func timeline(for configuration: PaceConfigIntent, in context: Context) async -> Timeline<PaceEntry> {
        let schedule = configuration.schedule
        let usage = UsageStore.load()
        let cal = Calendar.current
        let now = Date.now
        let minute = cal.component(.minute, from: now)
        let base = cal.date(bySetting: .second, value: 0, of: cal.date(byAdding: .minute, value: -(minute % 10), to: now) ?? now) ?? now
        var entries = [PaceEntry(date: now, snapshot: PaceSnapshot(schedule: schedule, now: now), usage: usage)]
        for i in 1...72 {
            let d = base.addingTimeInterval(Double(i) * 600)
            entries.append(PaceEntry(date: d, snapshot: PaceSnapshot(schedule: schedule, now: d), usage: usage))
        }
        // The app pushes new data via reloadAllTimelines; this is just a fallback.
        return Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60)))
    }
}

// MARK: - Views

struct UsagioWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: PaceEntry
    var familyOverride: WidgetFamily? = nil

    var body: some View {
        switch familyOverride ?? family {
        case .systemSmall: small
        case .systemLarge: large
        default: medium
        }
    }

    private var s: PaceSnapshot { entry.snapshot }
    /// 0…1, nil when there is no data
    private var actual: Double? { entry.usage?.weeklyPercent.map { $0 / 100 } }
    private var status: PaceStatus? { actual.map { PaceStatus(actual: $0 * 100, pace: s.fraction * 100) } }

    private var small: some View {
        smallBody
            .overlay(alignment: .topTrailing) { RefreshButton(size: 9).offset(x: 6, y: -6) }
    }

    private var smallBody: some View {
        VStack(spacing: 7) {
            PaceRing(pace: s.fraction, actual: actual, lineWidth: 11, labelInset: 2.7)
            if let status {
                Text(status.text)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(PaceStyle.color(for: status))
                    .lineLimit(1).minimumScaleFactor(0.7)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.clockwise")
                    Text(s.remainingText)
                }
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var medium: some View {
        HStack(spacing: 16) {
            PaceRing(pace: s.fraction, actual: actual, lineWidth: 11, showsCaption: false)
            VStack(alignment: .leading, spacing: 5) {
                header(compact: true)
                if let actual, let status {
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        mini("Used", (actual * 100).percentString, PaceStyle.color(for: status))
                        mini("Optimal", (s.fraction * 100).percentString, .white)
                    }
                    Text(status.text + footerSuffix)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(1).minimumScaleFactor(0.7)
                } else {
                    Text("Optimal usage")
                        .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    Text((s.fraction * 100).percentString)
                        .font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(.white)
                }
                Spacer(minLength: 0)
                WeekBar(snapshot: s, actual: actual, height: 7)
            }
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 14) {
            header(compact: false)
            HStack(spacing: 18) {
                PaceRing(pace: s.fraction, actual: actual, lineWidth: 14)
                    .frame(width: 130, height: 130)
                VStack(alignment: .leading, spacing: 9) {
                    if let actual, let status {
                        stat("Actually used", (actual * 100).percentString, PaceStyle.color(for: status))
                        stat("Optimal", (s.fraction * 100).percentString)
                        stat("Status", status.text, PaceStyle.color(for: status), size: 15)
                    } else {
                        stat("Optimal usage", (s.fraction * 100).percentString)
                        stat("Remaining", (100 - s.fraction * 100).percentString)
                    }
                    stat("Daily budget", "≈ " + s.dailyBudget.percentString, size: 15)
                }
            }
            if let actual, s.fraction > 0.03 {
                let projected = actual / s.fraction * 100
                HStack(spacing: 6) {
                    Image(systemName: projected > 100 ? "exclamationmark.triangle.fill" : "chart.line.uptrend.xyaxis")
                        .foregroundStyle(projected > 100 ? PaceStyle.bad : PaceStyle.good)
                    Text(projected > 100
                         ? "At this pace you'll hit the limit in \(PaceSnapshot.duration((1 - actual) / (actual / s.nextReset.timeIntervalSince(s.lastReset) / s.fraction)))"
                         : "At this pace you'll end the week at \(Int(projected.rounded()))%")
                        .foregroundStyle(.white.opacity(0.8))
                }
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            }
            if let sp = entry.usage?.sessionPercent {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("5h window").foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text(sp.percentString).foregroundStyle(.white)
                    }
                    .font(.system(size: 11, weight: .medium))
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.10))
                            Capsule().fill(Color.white.opacity(0.55)).frame(width: max(g.size.width * min(sp / 100, 1), 5))
                        }
                    }
                    .frame(height: 5)
                }
            }
            Spacer(minLength: 0)
            WeekBar(snapshot: s, actual: actual, height: 10)
            if entry.usage == nil, let e = UsageStore.loadWithError().1 {
                Text("No data: \(e)")
                    .font(.system(size: 9))
                    .foregroundStyle(PaceStyle.bad)
                    .lineLimit(3)
            }
            if let u = entry.usage {
                Text("Updated \(u.ageText)" + (u.error.map { " · \($0)" } ?? ""))
                    .font(.system(size: 9))
                    .foregroundStyle(.white.opacity(0.4))
                    .lineLimit(1)
            }
        }
    }

    private var footerSuffix: String {
        guard let u = entry.usage else { return "" }
        return u.isStale ? " · data \(u.ageText)" : ""
    }

    private func header(compact: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkle")
                .foregroundStyle(PaceStyle.accent)
            Text("Claude limit")
                .foregroundStyle(.white)
                .fixedSize()
            Spacer(minLength: 4)
            ViewThatFits(in: .horizontal) {
                Text(compact ? s.remainingText : "resets \(s.resetLabel) · \(s.remainingText)")
                Text(s.remainingText)
                Color.clear.frame(width: 0, height: 0)
            }
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)
            RefreshButton(size: 9)
        }
        .font(.system(size: 11, weight: .semibold))
    }

    private func mini(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func stat(_ title: String, _ value: String, _ color: Color = .white, size: CGFloat = 20) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.system(size: size, weight: .bold, design: .rounded)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

struct UsagioWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "UsagioPace", intent: PaceConfigIntent.self, provider: PaceProvider()) { entry in
            UsagioWidgetView(entry: entry)
                .containerBackground(for: .widget) { PaceStyle.background }
        }
        .configurationDisplayName("Claude limit pace")
        .description("Actual vs. optimal usage of your weekly limit.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct UsagioWidgetBundle: WidgetBundle {
    var body: some Widget { UsagioWidget() }
}
