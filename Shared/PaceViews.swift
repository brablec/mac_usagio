import SwiftUI

enum PaceStyle {
    static let accent = Color(red: 0.85, green: 0.47, blue: 0.34)
    static let good = Color(red: 0.42, green: 0.80, blue: 0.56)
    static let bad = Color(red: 0.95, green: 0.36, blue: 0.36)

    static let paceGradient = AngularGradient(
        colors: [Color(red: 0.98, green: 0.62, blue: 0.40), accent, Color(red: 0.72, green: 0.33, blue: 0.47), Color(red: 0.98, green: 0.62, blue: 0.40)],
        center: .center, startAngle: .degrees(-90), endAngle: .degrees(270)
    )
    static let background = LinearGradient(
        colors: [Color(red: 0.13, green: 0.11, blue: 0.10), Color(red: 0.20, green: 0.14, blue: 0.12)],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    static func color(for status: PaceStatus) -> Color {
        switch status {
        case .under: return good
        case .onTrack: return accent
        case .over: return bad
        }
    }

    static func fill(for status: PaceStatus?) -> LinearGradient {
        let c = status.map(color(for:)) ?? accent
        return LinearGradient(colors: [c.opacity(0.75), c], startPoint: .leading, endPoint: .trailing)
    }
}

/// Prstenec: oblouk = skutečné čerpání (nebo tempo, když data chybí), bílá značka = kde bys měl optimálně být.
struct PaceRing: View {
    let pace: Double            // 0…1
    var actual: Double? = nil   // 0…1
    var lineWidth: CGFloat = 12
    var showsLabel = true
    var showsCaption = true
    var labelInset: CGFloat = 2.1

    private var status: PaceStatus? { actual.map { PaceStatus(actual: $0 * 100, pace: pace * 100) } }

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.10), lineWidth: lineWidth)

            if let actual, let status {
                let c = PaceStyle.color(for: status)
                // Optimální tempo jako jemná stopa
                Circle()
                    .trim(from: 0, to: max(pace, 0.002))
                    .stroke(Color.white.opacity(0.13), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle()
                    .trim(from: 0, to: max(min(actual, 1), 0.002))
                    .stroke(
                        AngularGradient(colors: [c.opacity(0.6), c], center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * max(actual, 0.01))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: c.opacity(0.5), radius: 4)
                paceMarker
            } else {
                Circle()
                    .trim(from: 0, to: max(pace, 0.002))
                    .stroke(PaceStyle.paceGradient, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .shadow(color: PaceStyle.accent.opacity(0.5), radius: 4)
            }

            if showsLabel { label.padding(lineWidth * labelInset) }
        }
    }

    /// Bílá ryska v místě optimálního tempa.
    private var paceMarker: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            Capsule()
                .fill(.white)
                .frame(width: max(lineWidth * 0.28, 2.5), height: lineWidth * 1.5)
                .shadow(color: .black.opacity(0.5), radius: 1.5)
                .offset(y: -size / 2)
                .rotationEffect(.degrees(pace * 360))
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
    }

    private var label: some View {
        let main = actual ?? pace
        return VStack(spacing: 0) {
            (Text("\(Int((main * 100).rounded()))")
                .font(.system(size: 100, weight: .bold, design: .rounded))
             + Text("%")
                .font(.system(size: 50, weight: .semibold, design: .rounded)))
                .minimumScaleFactor(0.1)
                .lineLimit(1)
            if showsCaption {
                Text(actual == nil ? "optimálně" : "tempo \(Int((pace * 100).rounded())) %")
                    .font(.system(size: 22, weight: .medium))
                    .minimumScaleFactor(0.1)
                    .lineLimit(1)
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .foregroundStyle(.white)
    }
}

/// Vodorovný pruh přes celé týdenní okno: výplň = skutečné čerpání, bílá tečka = teď (optimum).
struct WeekBar: View {
    let snapshot: PaceSnapshot
    var actual: Double? = nil  // 0…1
    var height: CGFloat = 10

    var body: some View {
        let fill = actual ?? snapshot.fraction
        let status = actual.map { PaceStatus(actual: $0 * 100, pace: snapshot.fraction * 100) }
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                let w = geo.size.width
                let knob = height + 4
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.10))
                    if actual != nil {
                        Capsule().fill(Color.white.opacity(0.10))
                            .frame(width: max(w * snapshot.fraction, height))
                    }
                    Capsule()
                        .fill(PaceStyle.fill(for: status))
                        .frame(width: max(w * min(fill, 1), height))
                    ForEach(Array(snapshot.dayMarks.dropFirst().enumerated()), id: \.offset) { _, mark in
                        Rectangle()
                            .fill(Color.black.opacity(0.35))
                            .frame(width: 1, height: height)
                            .offset(x: w * mark.fraction)
                    }
                    Circle()
                        .fill(.white)
                        .frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.4), radius: 2)
                        .offset(x: min(max(w * snapshot.fraction - knob / 2, 0), w - knob))
                }
            }
            .frame(height: height + 4)

            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .topLeading) {
                    ForEach(Array(snapshot.dayMarks.enumerated()), id: \.offset) { _, mark in
                        Text(mark.label)
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .offset(x: w * mark.fraction)
                    }
                }
            }
            .frame(height: 11)
        }
    }
}

extension Double {
    /// "62,8 %"
    var czPercent: String { String(format: "%.1f %%", self).replacingOccurrences(of: ".", with: ",") }
}
