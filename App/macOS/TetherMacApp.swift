import SwiftUI

@main
struct TetherMacApp: App {
    static let mainWindow = "main"

    @State private var model = MacModel()
    @AppStorage(OnboardingKeys.menuBar) private var showsMenuBar = true

    init() {
        OnboardingKeys.adoptExistingSetup()
    }

    var body: some Scene {
        WindowGroup(id: Self.mainWindow) {
            MacWindowRoot()
                .environment(model)
                // 608 of content plus the 52 pt toolbar: the window's minimum is 980×660.
                .frame(minWidth: 980, minHeight: 608)
        }
        .defaultSize(width: 1240, height: 820)
        .commands { TetherCommands(model: model) }

        Settings {
            MacSettingsView().environment(model)
        }

        // Written back only on a real change: SwiftUI sets isInserted again whenever the status item resizes
        // (the label going from a heart to "♥ 74"), and every write to a stored setting rebuilt the app, its
        // menus and the window, which resized the item again. That loop pinned the main thread at 100%.
        MenuBarExtra(isInserted: Binding(get: { showsMenuBar },
                                         set: { if $0 != showsMenuBar { showsMenuBar = $0 } })) {
            MenuBarContent().environment(model)
        } label: {
            MenuBarLabel().environment(model)
        }
        .menuBarExtraStyle(.window)
    }
}
