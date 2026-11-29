import SwiftUI
import TetherSnapshot
import WidgetKit

/// Day dial: a 24-hour face with midnight at the top. Sleep and deep sleep in dusk, the sharpest window in
/// green, workouts in ember, stress as amber ticks inside the ring, bedtime as a moon dot, and a white bead
/// at now. Charge sits in the middle. The medium size adds a legend.
struct DialFace: View {
    let entry: CanvasEntry
    let family: WidgetFamily

    static let sleepColour = Color(red: 91 / 255, green: 102 / 255, blue: 201 / 255)
    static let stressColour = Color(red: 242 / 255, green: 184 / 255, blue: 75 / 255)

    private var plan: DayPlan? { entry.todayPlan }
    private var layout: DialLayout { .make(canvas: entry.today, plan: plan) }
    private var dayStart: Int { Int(Calendar.current.startOfDay(for: entry.date).timeIntervalSince1970) }

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 16) {
                    dial.frame(width: 138, height: 138)
                    legend
                }
            } else {
                dial
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var dial: some View {
        ZStack {
            DialRing(layout: layout, now: DialLayout.angle(of: entry.now, dayStart: dayStart),
                     sharpest: WidgetPalette.zone("Green"))
            VStack(spacing: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text(plan?.chargePercent.map(String.init) ?? "–")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                    if plan?.chargePercent != nil {
                        Text("%").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(WidgetPalette.sub)
                    }
                }
                .monospacedDigit()
                Eyebrow(text: "Charge", tint: WidgetPalette.zone(plan?.zoneName))
                Text(WidgetClock.time(entry.now)).font(.system(size: 10, weight: .medium)).foregroundStyle(WidgetPalette.sub)
            }
            .foregroundStyle(WidgetPalette.text)
        }
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: 7) {
            Eyebrow(text: "Your day", tint: WidgetPalette.zone(plan?.zoneName))
            row(Self.sleepColour, plan?.sleepMin.map { "Slept \(Durations.text($0))" } ?? "No night yet")
            row(WidgetPalette.zone("Green"), plan?.sharpest.map { "Sharpest \(clock($0.lowerBound))–\(clock($0.upperBound))" }
                ?? "Sharpest window soon")
            row(WidgetPalette.ember, workoutLine)
            row(WidgetPalette.duskLight, plan?.bedtimeAt.map { "Bed \(WidgetClock.time($0))" } ?? "No bedtime yet")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var workoutLine: String {
        guard let workouts = entry.today?.workouts, let last = workouts.last else { return "No workout yet" }
        let minutes = Double(workouts.reduce(0) { $0 + $1.end - $1.start }) / 60
        let kind = workouts.count == 1 ? last.kind.capitalized : "\(workouts.count) workouts"
        return "\(kind) · \(Durations.text(minutes))"
    }

    private func row(_ colour: Color, _ text: String) -> some View {
        HStack(spacing: 7) {
            Circle().fill(colour).frame(width: 7, height: 7)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(WidgetPalette.text)
                .lineLimit(1).minimumScaleFactor(0.75)
        }
    }

    private func clock(_ minute: Int) -> String {
        WidgetClock.time(dayStart + minute * 60).replacingOccurrences(of: ":00", with: "")
    }

    private var accessibility: String {
        let charge = plan?.chargePercent.map { "Charge \($0) percent. " } ?? ""
        return charge + "Your day on a 24 hour dial: \(layout.sleep.count) sleep stretches, \(layout.workouts.count) workouts, \(layout.stress.count) stressed hours."
    }
}

/// The ring itself, drawn in one pass.
struct DialRing: View {
    let layout: DialLayout
    /// Degrees from the top.
    let now: Double
    let sharpest: Color

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let line = side * 0.075
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = side / 2 - line * 0.95
            func arc(_ span: DialLayout.Arc, _ r: CGFloat = radius) -> Path {
                Path { path in
                    path.addArc(center: centre, radius: r, startAngle: .degrees(span.from - 90),
                                endAngle: .degrees(span.to - 90), clockwise: false)
                }
            }
            func point(_ degrees: Double, _ r: CGFloat) -> CGPoint {
                let radians = degrees * .pi / 180
                return CGPoint(x: centre.x + r * sin(radians), y: centre.y - r * cos(radians))
            }
            let round = StrokeStyle(lineWidth: line, lineCap: .round)
            context.stroke(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)),
                           with: .color(.white.opacity(0.08)), lineWidth: line)
            for span in layout.sleep { context.stroke(arc(span), with: .color(DialFace.sleepColour), style: round) }
            for span in layout.deep { context.stroke(arc(span), with: .color(WidgetPalette.dusk), style: StrokeStyle(lineWidth: line)) }
            if let span = layout.sharpest { context.stroke(arc(span), with: .color(sharpest.opacity(0.85)), style: round) }
            for span in layout.workouts { context.stroke(arc(span), with: .color(WidgetPalette.ember), style: round) }
            for tick in layout.stress {
                var path = Path()
                path.move(to: point(tick.angle, radius - line * 1.15))
                path.addLine(to: point(tick.angle, radius - line * 1.85))
                context.stroke(path, with: .color(DialFace.stressColour.opacity(0.35 + 0.65 * tick.strength)),
                               style: StrokeStyle(lineWidth: side * 0.017, lineCap: .round))
            }
            if let bed = layout.bedtime {
                let at = point(bed, radius), dot = line * 0.42
                context.fill(Path(ellipseIn: CGRect(x: at.x - dot, y: at.y - dot, width: dot * 2, height: dot * 2)),
                             with: .color(WidgetPalette.duskLight))
            }
            let bead = point(now, radius), size = line * 0.68
            let beadRect = CGRect(x: bead.x - size, y: bead.y - size, width: size * 2, height: size * 2)
            context.fill(Path(ellipseIn: beadRect), with: .color(WidgetPalette.text))
            context.stroke(Path(ellipseIn: beadRect), with: .color(WidgetPalette.ink), lineWidth: line * 0.28)
        }
    }
}
