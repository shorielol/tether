import TetherCore
import UIKit
import UserNotifications

/// Asks "what was it?" right after you double-tap the strap. Your recent names are one-tap answers;
/// "Name it…" takes a new one. Tapping the notification itself opens Marks.
@MainActor
final class MarkNotifier: NSObject, UNUserNotificationCenterDelegate {
    nonisolated static let category = "tether.mark"
    nonisolated static let nameAction = "tether.mark.name"
    nonisolated static let labelPrefix = "tether.mark.label:"
    /// Quick replies shown on the notification, besides "Name it…".
    static let quickReplies = 3

    nonisolated static let workoutCategory = "tether.workout"
    nonisolated static let workoutOtherAction = "tether.workout.other"
    nonisolated static let sportPrefix = "tether.workout.sport:"

    /// A mark (unix seconds) was given a name from the notification.
    var onAnswer: ((Int, String) -> Void)?
    /// A workout (its start, unix seconds) was named from the notification, with the shape it was saved with.
    var onWorkoutAnswer: ((Int, Sport, [Double]?) -> Void)?

    /// "Workout 6:00–6:42 PM · 155 avg. Football?" with the likeliest sports as quick replies.
    func askAbout(_ workout: Workout, offering sports: [Sport]) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let quick = sports.map {
            UNNotificationAction(identifier: Self.sportPrefix + $0.id, title: $0.name,
                                 icon: UNNotificationActionIcon(systemImageName: $0.symbol))
        }
        let other = UNTextInputNotificationAction(identifier: Self.workoutOtherAction, title: "Something else…",
                                                  textInputButtonTitle: "Save",
                                                  textInputPlaceholder: "Football, yoga, climbing…")
        await setCategory(UNNotificationCategory(identifier: Self.workoutCategory, actions: quick + [other],
                                                 intentIdentifiers: []))
        let content = UNMutableNotificationContent()
        content.title = WorkoutPrompt.title(workout)
        content.body = WorkoutPrompt.body(workout) + " Press and hold to answer."
        content.categoryIdentifier = Self.workoutCategory
        var info: [String: Any] = ["workout": workout.start]
        if let signature = workout.signature { info["signature"] = signature }
        content.userInfo = info
        try? await center.add(UNNotificationRequest(identifier: "tether.workout.\(workout.start)", content: content,
                                                    trigger: nil))
    }

    /// Adds or replaces one category, keeping the others, so a waiting mark keeps its quick replies.
    private func setCategory(_ category: UNNotificationCategory) async {
        let center = UNUserNotificationCenter.current()
        let others = await center.notificationCategories().filter { $0.identifier != category.identifier }
        center.setNotificationCategories(others.union([category]))
    }

    func ask(about mark: Int, offering labels: [String]) async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let quick = labels.prefix(Self.quickReplies).map {
            UNNotificationAction(identifier: Self.labelPrefix + $0, title: $0)
        }
        let name = UNTextInputNotificationAction(identifier: Self.nameAction, title: "Name it…",
                                                 textInputButtonTitle: "Save",
                                                 textInputPlaceholder: "Coffee, exam, nap…")
        await setCategory(UNNotificationCategory(identifier: Self.category, actions: quick + [name],
                                                 intentIdentifiers: []))
        let content = UNMutableNotificationContent()
        let time = Date(timeIntervalSince1970: TimeInterval(mark)).formatted(date: .omitted, time: .shortened)
        content.title = "Marked \(time)"
        content.body = "What was it? Press and hold to name it."
        content.categoryIdentifier = Self.category
        content.userInfo = ["mark": mark]
        try? await center.add(UNNotificationRequest(identifier: "tether.mark.\(mark)", content: content, trigger: nil))
    }

    /// Suggests a minute of slow breathing; tapping it opens the breathing screen.
    func suggestBreather() async {
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "Stress is climbing"
        content.body = "Your HRV just dropped while you're at rest. A minute of slow breathing can help."
        content.userInfo = ["open": "tether://breathe"]
        try? await center.add(UNNotificationRequest(identifier: "tether.stress.\(Int(Date.now.timeIntervalSince1970))",
                                                    content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content
        if let link = content.userInfo["open"] as? String, let url = URL(string: link) {
            await MainActor.run { _ = UIApplication.shared.open(url) }
            return
        }
        let action = response.actionIdentifier
        let typed = (response as? UNTextInputNotificationResponse)?.userText
        if content.categoryIdentifier == Self.workoutCategory, let start = content.userInfo["workout"] as? Int {
            let signature = content.userInfo["signature"] as? [Double]
            let sport: Sport? = if action == Self.workoutOtherAction,
                                   let typed, !typed.trimmingCharacters(in: .whitespaces).isEmpty {
                Sport.named(typed)
            } else if action.hasPrefix(Self.sportPrefix) {
                Sport.lookup(String(action.dropFirst(Self.sportPrefix.count)))
            } else {
                nil
            }
            guard let sport else { return }
            await MainActor.run { onWorkoutAnswer?(start, sport, signature) }
            return
        }
        guard content.categoryIdentifier == Self.category, let mark = content.userInfo["mark"] as? Int else { return }
        await MainActor.run {
            if action == Self.nameAction, let typed {
                onAnswer?(mark, typed)
            } else if action.hasPrefix(Self.labelPrefix) {
                onAnswer?(mark, String(action.dropFirst(Self.labelPrefix.count)))
            } else if action == UNNotificationDefaultActionIdentifier, let url = URL(string: "tether://marks") {
                UIApplication.shared.open(url)
            }
        }
    }
}
