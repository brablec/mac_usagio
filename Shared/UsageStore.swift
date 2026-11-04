import Foundation

/// Skutečné čerpání, které stahuje hlavní aplikace a čte widget.
struct UsageData: Codable, Equatable {
    var fetchedAt: Date
    /// 0…100
    var weeklyPercent: Double?
    var weeklyResetsAt: Date?
    /// 0…100 (5hodinové okno)
    var sessionPercent: Double?
    var sessionResetsAt: Date?
    var error: String?

    var isStale: Bool { Date.now.timeIntervalSince(fetchedAt) > 3600 }

    var ageText: String {
        let mins = Int(Date.now.timeIntervalSince(fetchedAt) / 60)
        if mins < 1 { return "teď" }
        return "před " + PaceSnapshot.duration(Double(mins) * 60)
    }
}

enum UsageStore {
    /// Darwin notifikace: widget žádá aplikaci o okamžité stažení dat.
    static let refreshNotification = "cz.brablec.usagio.refresh"

    /// Skutečný domovský adresář (i ze sandboxu widgetu, kde FileManager vrací kontejner).
    static var realHome: String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir { return String(cString: dir) }
        return NSHomeDirectory()
    }

    static var fileURL: URL {
        URL(fileURLWithPath: realHome)
            .appendingPathComponent("Library/Application Support/Usagio/usage.json")
    }

    static func load() -> UsageData? { loadWithError().0 }

    /// Data + popis chyby (pro diagnostiku ve widgetu).
    static func loadWithError() -> (UsageData?, String?) {
        let data: Data
        do { data = try Data(contentsOf: fileURL) } catch {
            return (nil, "čtení \(fileURL.path): \((error as NSError).domain) \((error as NSError).code)")
        }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        do { return (try dec.decode(UsageData.self, from: data), nil) } catch {
            return (nil, "dekódování: \(error)")
        }
    }

    static func save(_ usage: UsageData) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try enc.encode(usage).write(to: fileURL, options: .atomic)
    }
}

/// Porovnání skutečného čerpání s optimálním tempem.
enum PaceStatus {
    case under(Double), onTrack, over(Double)

    /// actual i pace v procentech 0…100
    init(actual: Double, pace: Double) {
        let diff = actual - pace
        if diff > 3 { self = .over(diff) } else if diff < -3 { self = .under(-diff) } else { self = .onTrack }
    }

    var text: String {
        switch self {
        case .under(let d): return "rezerva \(Int(d.rounded())) %"
        case .onTrack: return "přesně v tempu"
        case .over(let d): return "nad tempem o \(Int(d.rounded())) %"
        }
    }
}
