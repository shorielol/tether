import SwiftUI
import TetherCore

/// This week on Today: four rings, one per goal, filling as the days count. Tap to change the goals.
struct GoalsCard: View {
    @Environment(AppModel.self) private var model
    @State private var editing = false
    @State private var shown = false

    var body: some View {
        let progress = model.goalProgress
        let week = WeekGoals.week(containing: .now)
        Button { editing = true } label: {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("This week").font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.2)
                        .foregroundStyle(TetherBrand.sub)
                    Spacer()
                    Text(week.daysLeft == 1 ? "Last day" : "\(week.daysLeft) days left")
                        .font(.caption).foregroundStyle(TetherBrand.sub)
                }
                HStack(alignment: .top) {
                    ForEach(Array(progress.enumerated()), id: \.element.id) { index, goal in
                        GoalRing(goal: goal, title: GoalText.title(goal.kind, goals: model.goals), shown: shown,
                                 delay: Double(index) * Motion.stagger)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(16)
            .glass(cornerRadius: 22)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .entrance($shown, Motion.draw, delay: 0.2)
        .accessibilityHint("Changes your goals")
        .sheet(isPresented: $editing) {
            GoalsSheet(goals: model.goals) { model.goals = $0 }
                .presentationDetents([.medium, .large])
                .presentationBackground(TetherBrand.ink)
        }
    }
}

private struct GoalRing: View {
    let goal: GoalProgress
    let title: String
    let shown: Bool
    let delay: Double
    private static let size: CGFloat = 62

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle().stroke(TetherBrand.track, lineWidth: 6)
                Circle().trim(from: 0, to: shown ? goal.fraction : 0)
                    .stroke(GoalText.tint(goal.kind), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(Motion.draw.delay(delay), value: shown)
                Text("\(goal.done)/\(goal.of)").font(.subheadline.weight(.bold)).monospacedDigit()
            }
            .frame(width: Self.size, height: Self.size)
            Text(title).font(.caption).foregroundStyle(TetherBrand.sub).lineLimit(1).minimumScaleFactor(0.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(goal.done) of \(goal.of)")
    }
}

/// Short names for each goal and its colour.
enum GoalText {
    static func title(_ kind: GoalProgress.Kind, goals: WeekGoals) -> String {
        switch kind {
        case .sleep: "Sleep " + hours(goals.sleepHours)
        case .bedtime: "Bed by " + clock(goals.bedByMinute)
        case .effort: "Effort days"
        case .steps: goals.dailySteps % 1_000 == 0 ? "\(goals.dailySteps / 1_000)k steps" : "\(goals.dailySteps.formatted()) steps"
        }
    }

    static func tint(_ kind: GoalProgress.Kind) -> Color {
        switch kind {
        case .sleep: TetherBrand.dusk
        case .bedtime: Color(red: 183 / 255, green: 192 / 255, blue: 1)
        case .effort: TetherBrand.ember
        case .steps: TetherBrand.good
        }
    }

    static func hours(_ value: Double) -> String {
        value == value.rounded() ? "\(Int(value)) h" : String(format: "%.1f h", value)
    }

    /// "11:30" on the 12-hour clock without AM/PM, short enough for under a ring.
    static func clock(_ minute: Int) -> String {
        let hour = (minute / 60) % 12 == 0 ? 12 : (minute / 60) % 12
        return String(format: "%d:%02d", hour, minute % 60)
    }
}

/// Change the four goals. Each starts from your own numbers.
private struct GoalsSheet: View {
    @State var goals: WeekGoals
    let save: (WeekGoals) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Stepper("Sleep \(GoalText.hours(goals.sleepHours)) a night", value: $goals.sleepHours, in: 6...10, step: 0.5)
                    DatePicker("In bed by", selection: bedtime, displayedComponents: .hourAndMinute)
                    Stepper("\(goals.effortDays) days at the Effort target", value: $goals.effortDays, in: 1...7)
                    Stepper("\(goals.dailySteps.formatted()) steps a day", value: $goals.dailySteps, in: 2_000...20_000, step: 500)
                } footer: {
                    Text("Bedtime counts up to \(WeekGoals.bedGraceMinutes) minutes late. An Effort day is one that reaches that day's target, which follows your Charge.")
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Weekly goals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save(goals); dismiss() } }
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .tint(TetherBrand.ember)
    }

    private var bedtime: Binding<Date> {
        Binding(
            get: { Calendar.current.date(from: DateComponents(hour: goals.bedByMinute / 60, minute: goals.bedByMinute % 60)) ?? .now },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                goals.bedByMinute = (parts.hour ?? 23) * 60 + (parts.minute ?? 0)
            })
    }
}
