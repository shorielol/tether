import AppIntents
import SwiftUI
import WidgetKit

/// Controls for Control Center, the lock screen and the Action button. Each opens Tether at the right place:
/// syncing and workouts need the app's Bluetooth session, so they can't run inside the extension.
/// Compiled into both the app and the widget extension, so the system can run the intents in either.
enum TetherRoute: String, AppEnum {
    case workout, breathe, sync

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tether screen"
    static let caseDisplayRepresentations: [TetherRoute: DisplayRepresentation] = [
        .workout: "Start workout", .breathe: "Breathe", .sync: "Sync strap",
    ]

    var url: URL {
        switch self {
        case .workout: URL(string: "tether://workout/start")!
        case .breathe: URL(string: "tether://breathe")!
        case .sync: URL(string: "tether://sync")!
        }
    }
}

struct OpenTetherIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Tether"
    static let description = IntentDescription("Opens Tether to start a workout, breathe or sync the strap.")
    static let isDiscoverable = false

    @Parameter(title: "Screen") var route: TetherRoute

    init() {}

    init(_ route: TetherRoute) {
        self.route = route
    }

    func perform() async throws -> some IntentResult & OpensIntent {
        .result(opensIntent: OpenURLIntent(route.url))
    }
}

struct StartWorkoutControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "tether.control.workout") {
            ControlWidgetButton(action: OpenTetherIntent(.workout)) {
                Label("Start workout", systemImage: "figure.run")
            }
        }
        .displayName("Start workout")
        .description("Opens Tether's activity picker.")
    }
}

struct BreatheControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "tether.control.breathe") {
            ControlWidgetButton(action: OpenTetherIntent(.breathe)) {
                Label("Breathe", systemImage: "wind")
            }
        }
        .displayName("Breathe")
        .description("Opens a breathing session.")
    }
}

struct SyncStrapControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "tether.control.sync") {
            ControlWidgetButton(action: OpenTetherIntent(.sync)) {
                Label("Sync strap", systemImage: "arrow.triangle.2.circlepath")
            }
        }
        .displayName("Sync strap")
        .description("Opens Tether and syncs the strap's stored readings.")
    }
}
