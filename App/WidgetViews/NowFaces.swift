import SwiftUI
import TetherSnapshot
import WidgetKit

struct NowEntry: TimelineEntry {
    let date: Date
    let plan: DayPlan?
    let morning: MorningSnapshot?
    let view: NowView
    let relevance: TimelineEntryRelevance?

    init(date: Date, plan: DayPlan?, morning: MorningSnapshot?) {
        self.date = date
        self.plan = plan
        let now = Int(date.timeIntervalSince1970)
        let fresh = morning.flatMap { $0.isFresh(at: date) ? $0 : nil }
        var view = NowView.at(now, plan: plan)
        // The app may not have been opened yet this morning; the background check's numbers still count.
        if view == .empty, fresh != nil, Calendar.current.component(.hour, from: date) < NowView.morningEndsHour {
            view = .morning
        }
        self.morning = fresh
        self.view = view
        relevance = switch view {
        case .morning: TimelineEntryRelevance(score: 0.9)
        case .evening: TimelineEntryRelevance(score: 1)
        case .night: TimelineEntryRelevance(score: 0.5)
        case .day: TimelineEntryRelevance(score: 0.3)
        case .empty: TimelineEntryRelevance(score: 0)
        }
    }

    var link: String {
        switch view {
        case .morning, .day, .empty: "tether://today"
        case .evening, .night: "tether://sleep"
        }
    }

    var charge: Int? { plan?.chargePercent ?? morning?.charge.map { Int($0.rounded()) } }
    var zoneName: String? { plan?.zoneName ?? WidgetPalette.zoneName(charge) }
    var sleepMin: Double? { plan?.sleepMin ?? morning?.sleepMin }
}

/// What each moment says: an eyebrow, one headline and up to two short lines, plus its colour.
struct NowContent {
    let eyebrow: String
    let headline: Text
    let lines: [Text]
    let tint: Color

    init(entry: NowEntry) {
        let plan = entry.plan
        switch entry.view {
        case .morning:
            eyebrow = "Now · Charge"
            tint = WidgetPalette.zone(entry.zoneName)
            headline = Text(entry.charge.map { "\($0)%" } ?? "–") + Text(entry.zoneName.map { "  \($0)" } ?? "")
            lines = [plan?.advice.map(Text.init) ?? Text("This morning's Charge"),
                     Text([entry.sleepMin.map { "Slept \(Self.duration($0))" }, Self.target(plan)].compactMap { $0 }.joined(separator: " · "))]
        case .day(let event):
            eyebrow = event.map { "Now · " + Self.label($0.kind) } ?? "Now · Today"
            tint = event.map { Self.tint($0.kind) } ?? WidgetPalette.text
            headline = event.map { Self.headline($0, plan: plan) } ?? Text(Self.target(plan) ?? "Plan your day")
            lines = [event == nil ? nil : Self.target(plan).map(Text.init),
                     plan?.bedtimeAt.map { Text("Bed by ") + Text(Self.date($0), style: .time) }].compactMap { $0 }
        case .evening:
            eyebrow = "Now · Bedtime"
            tint = WidgetPalette.duskLight
            let bed = Self.date(plan?.bedtimeAt ?? 0)
            headline = Text(bed, style: .time)
            lines = [Text("in ") + Text(bed, style: .relative),
                     plan?.needMin.map { Text("for \(Self.duration($0))") } ?? Self.alarmLine(plan)].compactMap { $0 }
        case .night:
            eyebrow = "Now · Alarm"
            tint = WidgetPalette.duskLight
            headline = plan?.alarmAt.map { Text(Self.date($0), style: .time) + Text(plan?.alarmConfirmed == true ? " ✓" : "") }
                ?? Text("No alarm")
            lines = [Text(plan?.alarmAt == nil ? "Sleep well" : (plan?.alarmConfirmed == true ? "Set on your strap" : "Not on your strap yet")),
                     Text("Charge in the morning")]
        case .empty:
            eyebrow = "Tether"
            tint = WidgetPalette.sub
            headline = Text("Open Tether")
            lines = [Text("to plan today")]
        }
    }

    static func date(_ epoch: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(epoch)) }

    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return "\(total / 60) h \(String(format: "%02d", total % 60)) m"
    }

    static func target(_ plan: DayPlan?) -> String? {
        guard let low = plan?.targetLow, let high = plan?.targetHigh else { return nil }
        return "Effort \(low)–\(high)"
    }

    static func alarmLine(_ plan: DayPlan?) -> Text? {
        guard let alarm = plan?.alarmAt else { return nil }
        return Text("Alarm ") + Text(date(alarm), style: .time) + Text(plan?.alarmConfirmed == true ? " ✓" : "")
    }

    static func label(_ kind: NowView.Event.Kind) -> String {
        switch kind {
        case .sharpestFrom, .sharpestTill: "Sharpest"
        case .dip: "Dip"
        case .coffee: "Coffee"
        case .napFrom, .napTill: "Nap"
        }
    }

    static func tint(_ kind: NowView.Event.Kind) -> Color {
        switch kind {
        case .sharpestFrom, .sharpestTill: WidgetPalette.zone("Green")
        case .napFrom, .napTill: WidgetPalette.duskLight
        case .dip: WidgetPalette.ember
        case .coffee: WidgetPalette.zone("Yellow")
        }
    }

    /// The time it's about, as a range where the plan has one.
    static func headline(_ event: NowView.Event, plan: DayPlan?) -> Text {
        let time = Text(date(event.at), style: .time)
        switch event.kind {
        case .sharpestFrom:
            if let plan, let window = plan.sharpest {
                return time + Text(" – ") + Text(date(plan.dayStart + window.upperBound * 60), style: .time)
            }
            return Text("from ") + time
        case .napFrom:
            if let plan, let window = plan.napWindow {
                return time + Text(" – ") + Text(date(plan.dayStart + window.upperBound * 60), style: .time)
            }
            return Text("from ") + time
        case .sharpestTill, .napTill: return Text("till ") + time
        case .dip: return Text("around ") + time
        case .coffee: return Text("last by ") + time
        }
    }
}

/// The Now widget's face at each size: a line under the clock, a small square, or the medium with
/// Charge on the left and the moment (or today's energy curve) on the right.
struct NowFace: View {
    let entry: NowEntry
    let family: WidgetFamily

    var body: some View {
        let content = NowContent(entry: entry)
        switch family {
        case .accessoryRectangular: rectangular(content)
        case .systemMedium: medium(content)
        default: small(content)
        }
    }

    private func rectangular(_ content: NowContent) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(content.eyebrow).font(.system(size: 10, weight: .heavy)).textCase(.uppercase).widgetAccentable()
            content.headline.font(.system(size: 16, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
            content.lines.first?.font(.caption).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func small(_ content: NowContent) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(text: content.eyebrow, tint: content.tint)
            Spacer(minLength: 0)
            content.headline.font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(WidgetPalette.text)
                .lineLimit(2).minimumScaleFactor(0.6)
            ForEach(Array(content.lines.prefix(2).enumerated()), id: \.offset) { _, line in
                line.font(.caption).foregroundStyle(WidgetPalette.sub).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func medium(_ content: NowContent) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Eyebrow(text: "Now", tint: WidgetPalette.zone(entry.zoneName))
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(entry.charge.map(String.init) ?? "–").font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                    if entry.charge != nil { Text("%").font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(WidgetPalette.sub) }
                }
                .foregroundStyle(WidgetPalette.text)
                Text(chargeLine).font(.caption).foregroundStyle(WidgetPalette.sub).lineLimit(3).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .frame(width: 100, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                if case .morning = entry.view {
                    Eyebrow(text: "Today", tint: WidgetPalette.sub)
                } else {
                    Eyebrow(text: content.eyebrow.replacingOccurrences(of: "Now · ", with: ""), tint: content.tint)
                }
                if case .day = entry.view, let plan = entry.plan, plan.energy.count >= 2 {
                    content.headline.font(.system(size: 15, weight: .bold)).foregroundStyle(WidgetPalette.text).lineLimit(1).minimumScaleFactor(0.7)
                    EnergyCurve(plan: plan, now: entry.date)
                } else if case .morning = entry.view, let plan = entry.plan, plan.energy.count >= 2 {
                    (plan.sharpest.map { Text("Sharpest ") + Text(NowContent.date(plan.dayStart + $0.lowerBound * 60), style: .time) } ?? Text("Your day"))
                        .font(.system(size: 15, weight: .bold)).foregroundStyle(WidgetPalette.text).lineLimit(1).minimumScaleFactor(0.7)
                    EnergyCurve(plan: plan, now: entry.date)
                } else {
                    content.headline.font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(WidgetPalette.text)
                        .lineLimit(1).minimumScaleFactor(0.6)
                    ForEach(Array(content.lines.prefix(2).enumerated()), id: \.offset) { _, line in
                        line.font(.caption).foregroundStyle(WidgetPalette.sub).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var chargeLine: String {
        let zone = entry.zoneName.map { "Charge \($0.lowercased())" }
        return [zone, NowContent.target(entry.plan)].compactMap { $0 }.joined(separator: " · ").nonEmpty ?? "Charge after you wake"
    }
}

/// Today's forecast alertness, 06:00 to midnight: a filled line, the sharpest window shaded, a dot for now
/// and the afternoon dip marked.
struct EnergyCurve: View {
    let plan: DayPlan
    let now: Date

    var body: some View {
        GeometryReader { geo in
            let points = plan.energy.enumerated().map { index, level in
                CGPoint(x: geo.size.width * CGFloat(index) / CGFloat(plan.energy.count - 1),
                        y: geo.size.height * (1 - CGFloat(level) / 100))
            }
            let green = WidgetPalette.zone("Green")
            ZStack(alignment: .topLeading) {
                if let sharp = plan.sharpest {
                    let x0 = x(sharp.lowerBound, geo.size.width), x1 = x(sharp.upperBound, geo.size.width)
                    Rectangle().fill(green.opacity(0.14)).frame(width: max(2, x1 - x0)).offset(x: x0)
                }
                Path { path in
                    path.addLines(points)
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    path.addLine(to: CGPoint(x: 0, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(LinearGradient(colors: [green.opacity(0.4), green.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { path in path.addLines(points) }
                    .stroke(green, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .widgetAccentable()
                if let dip = plan.dipMinute {
                    Text("dip " + NowContent.date(plan.dayStart + dip * 60).formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(WidgetPalette.sub)
                        .position(x: min(max(x(dip, geo.size.width), 20), geo.size.width - 20), y: geo.size.height - 6)
                }
                let nowX = x(Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now), geo.size.width)
                if nowX >= 0, nowX <= geo.size.width {
                    Circle().fill(WidgetPalette.ember).frame(width: 8, height: 8)
                        .position(x: nowX, y: y(at: nowX, points: points))
                }
            }
        }
        .padding(.top, 4)
        .accessibilityLabel("Energy forecast for today")
    }

    /// Minutes after midnight to x, on a 06:00–24:00 axis.
    private func x(_ minute: Int, _ width: CGFloat) -> CGFloat { width * CGFloat(minute - 360) / CGFloat(18 * 60) }

    private func y(at x: CGFloat, points: [CGPoint]) -> CGFloat {
        guard let after = points.firstIndex(where: { $0.x >= x }), after > 0 else { return points.first?.y ?? 0 }
        let a = points[after - 1], b = points[after]
        let t = b.x == a.x ? 0 : (x - a.x) / (b.x - a.x)
        return a.y + (b.y - a.y) * t
    }
}

/// Tonight on the home screen: the bedtime, how long it buys, and the last four nights against your goal.
struct TonightFace: View {
    let plan: DayPlan?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(text: "Tonight", tint: WidgetPalette.duskLight)
            if let bed = plan?.bedtimeAt {
                Text(NowContent.date(bed), style: .time)
                    .font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(WidgetPalette.text)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Text(plan?.needMin.map { "bed for \(NowContent.duration($0))" } ?? "bedtime")
                    .font(.caption).foregroundStyle(WidgetPalette.sub)
            } else {
                Text("–").font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(WidgetPalette.sub)
                Text("after a night or two").font(.caption).foregroundStyle(WidgetPalette.sub)
            }
            Spacer(minLength: 0)
            if let nights = plan?.recentBedtimes, !nights.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(nights.enumerated()), id: \.offset) { _, onTime in
                        Capsule().fill(onTime ? WidgetPalette.dusk : WidgetPalette.track).frame(height: 6)
                    }
                }
                .widgetAccentable()
                Text("\(nights.filter { $0 }.count) of \(nights.count) nights on time")
                    .font(.system(size: 10)).foregroundStyle(WidgetPalette.sub)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
