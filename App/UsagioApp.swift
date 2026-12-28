import ServiceManagement
import SwiftUI
import notify

final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Refresh button in the widget (usagio://refresh)
    func application(_ application: NSApplication, open urls: [URL]) {
        if urls.contains(UsageStore.refreshURL) { notify_post(UsageStore.refreshNotification) }
    }
}

@main
struct UsagioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var fetcher = UsageFetcher()
    @AppStorage("weekday") private var weekday = ResetSchedule.default.weekday
    @AppStorage("hour") private var hour = ResetSchedule.default.hour
    @AppStorage("minute") private var minute = ResetSchedule.default.minute

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(fetcher)
        } label: {
            menuLabel
                .task { fetcher.start() }
        }
        .menuBarExtraStyle(.window)
    }

    private var menuLabel: some View {
        let pace = PaceSnapshot(schedule: ResetSchedule(weekday: weekday, hour: hour, minute: minute)).fraction * 100
        let text: String
        if let w = fetcher.usage?.weeklyPercent {
            text = "\(Int(w.rounded())) / \(Int(pace.rounded())) %"
        } else {
            text = "\(Int(pace.rounded())) %"
        }
        return HStack(spacing: 3) {
            Image(systemName: "gauge.with.dots.needle.33percent")
            Text(text)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var fetcher: UsageFetcher
    @AppStorage("weekday") private var weekday = ResetSchedule.default.weekday
    @AppStorage("hour") private var hour = ResetSchedule.default.hour
    @AppStorage("minute") private var minute = ResetSchedule.default.minute
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    private var schedule: ResetSchedule { ResetSchedule(weekday: weekday, hour: hour, minute: minute) }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let s = PaceSnapshot(schedule: schedule, now: ctx.date)
            let actual = fetcher.usage?.weeklyPercent.map { $0 / 100 }
            let status = actual.map { PaceStatus(actual: $0 * 100, pace: s.fraction * 100) }

            VStack(spacing: 18) {
                PaceRing(pace: s.fraction, actual: actual, lineWidth: 16)
                    .frame(width: 170, height: 170)

                if let status {
                    Text(status.text)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PaceStyle.color(for: status))
                }

                HStack(spacing: 22) {
                    if let actual, let status {
                        stat("Used", (actual * 100).percentString, PaceStyle.color(for: status))
                    }
                    stat("Optimal", (s.fraction * 100).percentString)
                    stat("Daily", "≈ " + s.dailyBudget.percentString)
                    stat("Resets in", s.remainingText)
                }

                WeekBar(snapshot: s, actual: actual, height: 10)

                if let sp = fetcher.usage?.sessionPercent {
                    HStack {
                        Text("5h window").foregroundStyle(.white.opacity(0.6))
                        Spacer()
                        Text(sp.percentString).foregroundStyle(.white)
                    }
                    .font(.system(size: 11, weight: .medium))
                }

                Divider().overlay(Color.white.opacity(0.15))

                HStack(spacing: 8) {
                    Text("Reset:").foregroundStyle(.white.opacity(0.7))
                    Picker("", selection: $weekday) {
                        ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { Text(PaceSnapshot.weekdayLong($0)).tag($0) }
                    }
                    .labelsHidden().frame(width: 110)
                    Picker("", selection: $hour) {
                        ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                    }
                    .labelsHidden().frame(width: 60)
                    Text(":")
                    Picker("", selection: $minute) {
                        ForEach(Array(stride(from: 0, to: 60, by: 5)), id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
                    }
                    .labelsHidden().frame(width: 60)
                }

                if let mismatch = resetMismatch(s) {
                    Text(mismatch)
                        .font(.system(size: 11))
                        .foregroundStyle(PaceStyle.accent)
                        .multilineTextAlignment(.center)
                }

                HStack {
                    Toggle("Launch at login", isOn: $launchAtLogin)
                        .toggleStyle(.checkbox)
                        .onChange(of: launchAtLogin) { _, on in
                            do {
                                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                            } catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                        }
                    Spacer()
                    Button { Task { await fetcher.refresh(force: true) } } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(fetcher.isLoading)
                    Button("Quit") { NSApp.terminate(nil) }
                }
                .font(.system(size: 11))

                Text(statusLine)
                    .font(.system(size: 10))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(22)
            .frame(width: 400)
            .background(PaceStyle.background)
            .preferredColorScheme(.dark)
        }
    }

    private var statusLine: String {
        var parts: [String] = []
        if let u = fetcher.usage {
            if u.weeklyPercent != nil { parts.append("Updated \(u.ageText)") }
            if let e = u.error { parts.append(e) }
        } else {
            parts.append("Loading usage…")
        }
        parts.append("Widget: right-click desktop → Edit Widgets → Usagio")
        return parts.joined(separator: " · ")
    }

    /// Warns when the configured reset differs from what the server reports.
    private func resetMismatch(_ s: PaceSnapshot) -> String? {
        guard let real = fetcher.usage?.weeklyResetsAt, abs(real.timeIntervalSince(s.nextReset)) > 30 * 60 else { return nil }
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: real)
        let h = cal.component(.hour, from: real), m = cal.component(.minute, from: real)
        return "Server reports reset on \(PaceSnapshot.weekdayLong(wd)) \(h):\(String(format: "%02d", m))"
    }

    private func stat(_ title: String, _ value: String, _ color: Color = .white) -> some View {
        VStack(spacing: 2) {
            Text(title).font(.system(size: 10)).foregroundStyle(.white.opacity(0.6))
            Text(value).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(color)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
