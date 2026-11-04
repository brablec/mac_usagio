import Foundation

/// Actual usage, fetched by the main app and read by the widget.
struct UsageData: Codable, Equatable {
    var fetchedAt: Date
    /// 0…100
    var weeklyPercent: Double?
    var weeklyResetsAt: Date?
    /// 0…100 (5-hour window)
    var sessionPercent: Double?
    var sessionResetsAt: Date?
    var error: String?

    var isStale: Bool { Date.now.timeIntervalSince(fetchedAt) > 3600 }

    var ageText: String {
        let mins = Int(Date.now.timeIntervalSince(fetchedAt) / 60)
        if mins < 1 { return "just now" }
        return PaceSnapshot.duration(Double(mins) * 60) + " ago"
    }
}

enum UsageStore {
    /// Darwin notification: the widget asks the app to fetch data right away.
    static let refreshNotification = "cz.brablec.usagio.refresh"

    /// Real home directory (even from the widget sandbox, where FileManager returns the container).
    static var realHome: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { return String(cString: dir) }
        return NSHomeDirectory()
    }

    static var fileURL: URL {
        URL(fileURLWithPath: realHome)
            .appendingPathComponent("Library/Application Support/Usagio/usage.json")
    }

    static func load() -> UsageData? { loadWithError().0 }

    /// Data + error description (for widget diagnostics).
    static func loadWithError() -> (UsageData?, String?) {
        let data: Data
        do { data = try Data(contentsOf: fileURL) } catch {
            return (nil, "read \(fileURL.path): \((error as NSError).domain) \((error as NSError).code)")
        }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        do { return (try dec.decode(UsageData.self, from: data), nil) } catch {
            return (nil, "decode: \(error)")
        }
    }

    static func save(_ usage: UsageData) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(usage).write(to: fileURL, options: .atomic)
    }
}

/// Actual usage compared with the optimal pace.
enum PaceStatus {
    case under(Double), onTrack, over(Double)

    /// actual and pace in percent 0…100
    init(actual: Double, pace: Double) {
        let diff = actual - pace
        if diff > 3 { self = .over(diff) } else if diff < -3 { self = .under(-diff) } else { self = .onTrack }
    }

    var text: String {
        switch self {
        case .under(let d): return "\(Int(d.rounded()))% under pace"
        case .onTrack: return "right on pace"
        case .over(let d): return "\(Int(d.rounded()))% over pace"
        }
    }
}
