import ActivityKit
import Foundation
import TetherCore
import TetherSnapshot

/// The charging Live Activity: "58% charging, full around 2:01 PM" on the lock screen and in the Dynamic
/// Island while the strap is on its charger. ActivityKit only lets the app start one while it's on screen,
/// so `canStart` is true from the foreground loop; updates and the end work from the background too.
@MainActor
final class ChargingActivityController {
    private var activity: Activity<ChargingAttributes>?

    init() {
        activity = Activity<ChargingAttributes>.activities.first { Self.isShowing($0) }
    }

    func sync(_ estimate: ChargeEstimate?, canStart: Bool) async {
        guard let estimate, estimate.charging else {
            await end()
            return
        }
        let status = ChargingStatus(percent: estimate.percent,
                                    fullAt: estimate.fullAt.map { Date(timeIntervalSince1970: TimeInterval($0)) },
                                    isFull: estimate.isFull)
        // Stale once the strap's charging event is too old to trust.
        let content = ActivityContent(state: status,
                                      staleDate: .now.addingTimeInterval(TimeInterval(ChargeEstimate.staleSeconds)))
        if let current = activity, Self.isShowing(current) {
            nonisolated(unsafe) let running = current
            await running.update(content)
            return
        }
        guard canStart, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activity = try Activity.request(attributes: ChargingAttributes(), content: content)
        } catch {
            // Live Activities are off for Tether; the charging sheet still shows it in the app.
            activity = nil
        }
    }

    func end() async {
        for running in Activity<ChargingAttributes>.activities {
            await running.end(nil, dismissalPolicy: .default)
        }
        activity = nil
    }

    private static func isShowing(_ activity: Activity<ChargingAttributes>) -> Bool {
        activity.activityState == .active || activity.activityState == .stale
    }
}
