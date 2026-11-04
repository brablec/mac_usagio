import Foundation
import notify
import WidgetKit

/// Stahuje skutečné čerpání z endpointu, který používá i `/usage` v Claude Code.
/// Je to jen čtení stavu (GET), žádné volání modelu, takže z limitu nic neubírá.
@MainActor
final class UsageFetcher: ObservableObject {
    @Published private(set) var usage: UsageData? = UsageStore.load()
    @Published private(set) var isLoading = false

    private var timer: Timer?
    private var notifyToken: Int32 = NOTIFY_TOKEN_INVALID
    private let interval: TimeInterval = 5 * 60

    func start() {
        guard timer == nil else { return }
        Task { await refresh() }
        // Tlačítko obnovit ve widgetu
        notify_register_dispatch(UsageStore.refreshNotification, &notifyToken, .main) { [weak self] _ in
            Task { @MainActor in await self?.refresh(force: true) }
        }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func refresh(force: Bool = false) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        var result: UsageData
        do {
            result = try await Self.fetch()
        } catch {
            // Ponechat poslední známé hodnoty, jen poznamenat chybu.
            result = usage ?? UsageData(fetchedAt: .distantPast)
            result.error = (error as? FetchError)?.message ?? error.localizedDescription
        }
        let changed = result != usage
        usage = result
        try? UsageStore.save(result)
        if changed || force { WidgetCenter.shared.reloadAllTimelines() }
    }

    // MARK: - Síť

    enum FetchError: Error {
        case noToken, expired, http(Int), badData
        var message: String {
            switch self {
            case .noToken: return "Nenašel jsem přihlášení Claude Code"
            case .expired: return "Token vypršel – stačí použít Claude Code"
            case .http(let c): return "Chyba serveru (\(c))"
            case .badData: return "Neočekávaná odpověď"
            }
        }
    }

    private static func fetch() async throws -> UsageData {
        let token = try readToken()
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("Usagio/1.0", forHTTPHeaderField: "User-Agent")
        req.timeoutInterval = 20

        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        if code == 401 { throw FetchError.expired }
        guard code == 200 else { throw FetchError.http(code) }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw FetchError.badData }

        func window(_ key: String) -> (Double?, Date?) {
            guard let w = json[key] as? [String: Any] else { return (nil, nil) }
            let util = (w["utilization"] as? NSNumber)?.doubleValue
            let reset = (w["resets_at"] as? String).flatMap(parseDate)
            return (util, reset)
        }
        let week = window("seven_day")
        let session = window("five_hour")
        guard week.0 != nil || session.0 != nil else { throw FetchError.badData }
        return UsageData(fetchedAt: .now, weeklyPercent: week.0, weeklyResetsAt: week.1,
                         sessionPercent: session.0, sessionResetsAt: session.1, error: nil)
    }

    private static func parseDate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    /// Přístupový token Claude Code: Keychain (macOS), případně ~/.claude/.credentials.json.
    private static func readToken() throws -> String {
        var raw: Data?
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = Pipe()
        if (try? p.run()) != nil {
            p.waitUntilExit()
            if p.terminationStatus == 0 { raw = out.fileHandleForReading.readDataToEndOfFile() }
        }
        if raw == nil {
            raw = try? Data(contentsOf: URL(fileURLWithPath: UsageStore.realHome + "/.claude/.credentials.json"))
        }
        guard let raw,
              let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty
        else { throw FetchError.noToken }
        if let exp = (oauth["expiresAt"] as? NSNumber)?.doubleValue, exp / 1000 < Date.now.timeIntervalSince1970 {
            throw FetchError.expired
        }
        return token
    }
}
