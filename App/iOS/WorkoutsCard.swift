import SwiftUI
import TetherCore

/// The day's workouts on the Effort screen: found from your heart rate or added by you. Tap one to change
/// its type or delete it.
struct WorkoutsCard: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Workout?
    @State private var adding = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Workouts").font(.headline)
                Spacer()
                Button("Add", systemImage: "plus") { adding = true }
                    .labelStyle(.titleAndIcon).font(.subheadline).tint(TetherBrand.text)
            }
            .padding(.bottom, 6)
            if model.workouts.isEmpty {
                Text("A sharp rise in heart rate while you're moving, for 12 minutes or more, shows here as a workout, and so does a walk of half an hour or more. You can add one too.")
                    .font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(model.workouts) { workout in
                Button { editing = workout } label: { row(workout) }.buttonStyle(.plain)
                if workout.id != model.workouts.last?.id { Divider().overlay(TetherBrand.cardStroke) }
            }
            Toggle(isOn: Binding(get: { model.workoutQuestions }, set: { model.workoutQuestions = $0 })) {
                Text("Ask me when Tether can't name a workout").font(.subheadline)
            }
            .tint(TetherBrand.ember)
            .padding(.top, 8)
            if !model.health.otherWorkouts.isEmpty {
                SectionLabel(text: "From other apps").padding(.top, 12)
                ForEach(model.health.otherWorkouts) { other in
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(other.name).font(.subheadline.weight(.semibold))
                            Text(other.app).font(.caption).foregroundStyle(TetherBrand.sub)
                        }
                        Spacer()
                        Text(other.start.formatted(date: .omitted, time: .shortened) + " · "
                             + Duration.seconds(other.end.timeIntervalSince(other.start)).formatted(.units(allowed: [.hours, .minutes], width: .narrow)))
                            .font(.subheadline).foregroundStyle(TetherBrand.sub).monospacedDigit()
                    }
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
        .sheet(item: $editing) { workout in
            WorkoutEditSheet(workout: workout).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $adding) { WorkoutAddSheet().presentationDetents([.medium, .large]) }
    }

    private func row(_ workout: Workout) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Label { Text(workout.name + (workout.isManual ? " · added" : workout.fromSteps ? " · from steps" : "")) }
                    icon: { SportIcon(symbol: workout.symbol) }
                    .font(.subheadline.weight(.semibold))
                Text("\(time(workout.start))–\(time(workout.end)) · \(workout.durationMin) min"
                     + (workout.averageBPM > 0 ? " · avg \(workout.averageBPM), peak \(workout.peakBPM)" : ""))
                    .font(.caption).foregroundStyle(TetherBrand.sub)
            }
            Spacer()
            if let effort = workout.effort {
                Text(String(format: "%.1f", effort)).font(.subheadline.weight(.semibold)).monospacedDigit()
            }
        }
        .padding(.vertical, 9)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Change its type or delete it")
    }

    private func time(_ ts: Int) -> String {
        Date(timeIntervalSince1970: TimeInterval(ts)).formatted(date: .omitted, time: .shortened)
    }
}

private struct WorkoutEditSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let workout: Workout
    @State private var sport: Sport

    init(workout: Workout) {
        self.workout = workout
        _sport = State(initialValue: workout.sport.flatMap(Sport.lookup) ?? .builtIn(workout.kind))
    }

    /// How the type was decided, and that picking one teaches Tether.
    private var note: String {
        if let learned = workout.learnedFrom {
            return "Learned from \(learned) of your workouts. Pick another and Tether learns that instead."
        }
        if workout.fromSteps { return "Found from the strap's step count. Pick the right type and it stays." }
        return "Tether guessed this from your heart rate and movement. Pick the right one and it stays, and the next workout like it gets the same name."
    }

    var body: some View {
        NavigationStack {
            Form {
                SportRow(sport: $sport)
                if !workout.kindIsYours {
                    Text(note).font(.footnote).foregroundStyle(TetherBrand.sub)
                }
                Button("Delete workout", role: .destructive) {
                    model.editWorkouts { $0.delete(workout.start) }
                    dismiss()
                }
            }
            .navigationTitle(workout.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.editWorkouts { $0.setSport(sport, for: workout.start, signature: workout.signature) }
                        dismiss()
                    }
                }
            }
        }
    }
}

private struct WorkoutAddSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var sport = Sport.builtIn(.run)
    @State private var start = Date.now.addingTimeInterval(-3_600)
    @State private var minutes = 30

    var body: some View {
        NavigationStack {
            Form {
                SportRow(sport: $sport)
                DatePicker("Started", selection: $start, in: Calendar.current.startOfDay(for: .now)...Date.now)
                Stepper("\(minutes) minutes", value: $minutes, in: 5...240, step: 5)
            }
            .navigationTitle("Add workout").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        let from = Int(start.timeIntervalSince1970)
                        model.editWorkouts { $0.add(start: from, end: from + minutes * 60, sport: sport) }
                        dismiss()
                    }
                }
            }
        }
    }
}
