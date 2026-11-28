import ActivityKit
import Foundation
import TetherSnapshot

/// Starts, updates and ends the workout Live Activity. Mirrors `RecordingActivityController`.
@MainActor
final class WorkoutActivityController {
    private var activity: Activity<WorkoutAttributes>?

    init() {
        activity = Activity<WorkoutAttributes>.activities.first { Self.isShowing($0) }
    }

    func start(kind: String, status: WorkoutStatus) {
        guard activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activity = try Activity.request(attributes: WorkoutAttributes(kind: kind),
                                            content: ActivityContent(state: status, staleDate: nil))
        } catch {
            // Live Activities turned off for Tether; the workout runs without the card.
            activity = nil
        }
    }

    func update(_ status: WorkoutStatus) async {
        guard let current = activity, Self.isShowing(current) else { return }
        nonisolated(unsafe) let running = current
        // Stale after two minutes without an update, so a frozen heart rate doesn't look live.
        await running.update(ActivityContent(state: status, staleDate: .now.addingTimeInterval(120)))
    }

    func end() async {
        for running in Activity<WorkoutAttributes>.activities {
            await running.end(nil, dismissalPolicy: .immediate)
        }
        activity = nil
    }

    private static func isShowing(_ activity: Activity<WorkoutAttributes>) -> Bool {
        activity.activityState == .active || activity.activityState == .stale
    }
}
