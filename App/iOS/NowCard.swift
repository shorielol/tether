import SwiftUI
import TetherCore
import TetherSnapshot

/// Today's top card: the same moment as the Now widget (Charge in the morning, the next thing on the plan
/// through the day, bedtime in the evening), re-read every minute so it changes while the app is open.
struct NowCard: View {
    let plan: DayPlan?

    var body: some View {
        TimelineView(.everyMinute) { context in
            if let summary = NowSummary.make(at: Int(context.date.timeIntervalSince1970), plan: plan) {
                DetailLink(summary.opens.detail, source: "now-card", cornerRadius: 22) {
                    NowCardBody(summary: summary, tint: tint(summary))
                }
            }
        }
    }

    private func tint(_ summary: NowSummary) -> Color {
        switch summary.moment {
        case .morning: plan?.chargePercent.map { TetherBrand.charge(ChargeZone(charge: Double($0))) } ?? TetherBrand.good
        case .afternoon: TetherBrand.headsUp
        case .evening, .night: TetherBrand.dusk
        }
    }
}

private struct NowCardBody: View {
    let summary: NowSummary
    let tint: Color
    @Environment(\.calmMotion) private var calm

    private static let moments: [NowSummary.Moment] = [.morning, .afternoon, .evening, .night]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("Now · \(summary.moment.rawValue)")
                    .font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.1)
                    .foregroundStyle(tint)
                Spacer()
                dots
                DetailChevron()
            }
            Text(summary.title)
                .font(.title3.weight(.semibold))
                .contentTransition(.opacity)
            if let detail = summary.detail {
                Text(detail).font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glass(cornerRadius: 22)
        .animation(calm ? Motion.fade : Motion.reveal, value: summary)
        .accessibilityElement(children: .combine)
    }

    /// Where the day has got to: the current moment is a wider pill.
    private var dots: some View {
        HStack(spacing: 4) {
            ForEach(Self.moments, id: \.self) { moment in
                Capsule()
                    .fill(moment == summary.moment ? tint : Color.white.opacity(0.25))
                    .frame(width: moment == summary.moment ? 16 : 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

extension NowSummary.Opens {
    var detail: TodayDetail {
        switch self {
        case .charge: .recovery
        case .energy: .energy
        case .sleep: .sleep
        }
    }
}

/// Tether's two linked rings, small: ember and dusk once today has counted, grey until then.
private struct LinkedRings: View {
    let lit: Bool

    var body: some View {
        HStack(spacing: -5) {
            Circle().stroke(lit ? TetherBrand.ember : TetherBrand.sub, lineWidth: 2.2).frame(width: 11, height: 11)
            Circle().stroke(lit ? TetherBrand.dusk : TetherBrand.sub, lineWidth: 2.2).frame(width: 11, height: 11)
        }
        .accessibilityHidden(true)
    }
}

/// Days in a row with the strap on, beside the strap chip. The rings light once today has counted.
struct StreakChip: View {
    let streak: WearStreak
    @State private var explaining = false

    var body: some View {
        Button { explaining = true } label: {
            HStack(spacing: 5) {
                LinkedRings(lit: streak.todayCounted)
                Text("\(streak.days)")
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                Text(streak.days == 1 ? "day" : "days").font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .lineLimit(1)
                    .contentTransition(.numericText(value: Double(streak.days)))
            }
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(TetherBrand.cardFill, in: .capsule)
            .overlay(Capsule().strokeBorder(TetherBrand.cardStroke))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .haptic(.selection, trigger: explaining)
        .popover(isPresented: $explaining) {
            VStack(alignment: .leading, spacing: 6) {
                Text(streak.days == 1 ? "1 day in a row" : "\(streak.days) days in a row").font(.headline)
                Text(note).font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(width: 260, alignment: .leading)
            .presentationCompactAdaptation(.popover)
        }
        .accessibilityLabel("Wear streak, \(streak.days) days")
        .accessibilityHint("Explains the streak")
    }

    private var note: String {
        let hours = Int(WearStreak.hoursForADay)
        if streak.todayCounted { return "Today counts already. A day joins once the strap has \(hours) hours of heart rate." }
        let left = max(WearStreak.hoursForADay - streak.todayHours, 0)
        return "Today joins after \(hours) hours on: about \(Int(left.rounded(.up))) h to go."
    }
}
