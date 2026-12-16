import SwiftUI
import TetherCore

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "tether.debugWidgets") {
                WidgetGallery()
            } else if model.onboarded {
                MainTabs()
            } else {
                PairingFlow()
            }
            #else
            if model.onboarded {
                MainTabs()
            } else {
                PairingFlow()
            }
            #endif
        }
        .background(TetherBrand.ink)
        .foregroundStyle(TetherBrand.text)
    }
}

struct MainTabs: View {
    enum Section: String { case today, health, trends }

    /// Where a `tether://` link or a screenshot launch lands. Sleep and the strap live behind Today.
    struct Destination {
        var section: Section
        var path: [TodayDetail] = []
        var strap = false
    }

    static func destination(_ name: String) -> Destination? {
        switch name {
        case "today": Destination(section: .today)
        case "health": Destination(section: .health)
        case "trends": Destination(section: .trends)
        case "sleep": Destination(section: .today, path: [.sleep])
        case "strap": Destination(section: .today, strap: true)
        case "marks": Destination(section: .today, path: [.marks])
        case "breathe": Destination(section: .today, path: [.breathe])
        case "coach": Destination(section: .today, path: [.coach])
        case "runs": Destination(section: .today, path: [.runs])
        default: nil
        }
    }

    @Environment(AppModel.self) private var model
    @State private var selection: Section
    @State private var todayPath: [TodayDetail]
    @State private var showingStrap: Bool
    @State private var showingCheckUp = false
    @State private var showingKinds = false
    @State private var showingCharging: Bool

    init() {
        var start = Destination(section: .today)
        var charging = false
        #if DEBUG
        // Screenshot runs pass `-tether.debugTab health`, `-tether.debugDetail stress` or `-tether.debugSheet strap|charging`.
        let defaults = UserDefaults.standard
        if let name = defaults.string(forKey: "tether.debugTab"), let destination = Self.destination(name) { start = destination }
        if let name = defaults.string(forKey: "tether.debugDetail"), let detail = TodayDetail(rawValue: name) { start.path = [detail] }
        if defaults.string(forKey: "tether.debugSheet") == "strap" { start.strap = true }
        charging = defaults.string(forKey: "tether.debugSheet") == "charging"
        #endif
        _selection = State(initialValue: start.section)
        _todayPath = State(initialValue: start.path)
        _showingStrap = State(initialValue: start.strap)
        _showingCharging = State(initialValue: charging)
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab("Today", systemImage: "sun.max", value: .today) {
                TodayView(path: $todayPath, showingStrap: $showingStrap)
            }
            Tab("Health", systemImage: "waveform.path.ecg", value: .health) { HealthView() }
            Tab("Trends", systemImage: "chart.bar", value: Section.trends) { TrendsView() }
        }
        .tabViewBottomAccessory {
            WorkoutAccessory(checkUp: { showingCheckUp = true },
                             breathe: { selection = .today; todayPath = [.breathe] },
                             ask: { selection = .today; todayPath = [.coach] })
        }
        .sheet(isPresented: $showingCheckUp) {
            CheckUpSheet().presentationBackground(TetherBrand.ink)
        }
        .sheet(isPresented: $showingCharging) {
            StrapChargingView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(TetherBrand.ink)
        }
        // Putting the strap on its charger while Tether is open shows the charging sheet once.
        .onChange(of: model.strapCharge?.charging) { was, now in
            if was == false, now == true { showingCharging = true }
        }
        .confirmationDialog("Start an activity", isPresented: $showingKinds, titleVisibility: .visible) {
            ForEach(Workout.Kind.allCases, id: \.self) { kind in
                Button(kind.name) { model.workout.choose(kind) }
            }
        }
        .fullScreenCover(isPresented: Binding(get: { model.workout.isShowing }, set: { model.workout.isShowing = $0 })) {
            LiveWorkoutScreen()
        }
        // Lock-screen widgets open `tether://today` or `tether://sleep`; the recording card opens `tether://strap`.
        .onOpenURL { url in
            if url.scheme == "tether", url.host() == "workout" {
                // The Start workout control opens the activity picker; other links open the live workout.
                if model.workout.live != nil {
                    model.workout.isShowing = true
                } else if url.path() == "/start" {
                    selection = .today
                    showingKinds = true
                }
                return
            }
            if url.scheme == "tether", url.host() == "charging" {
                showingCharging = true
                return
            }
            if url.scheme == "tether", url.host() == "sync" {
                selection = .today
                todayPath = []
                Task { await model.syncNow() }
                return
            }
            guard url.scheme == "tether", let destination = url.host().flatMap(Self.destination) else { return }
            selection = destination.section
            todayPath = destination.path
            showingStrap = destination.strap
        }
    }
}

/// Shared scroll container so every tab has the same margins and background.
struct TabScreen<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var content: Content

    /// The backdrop follows the Charge shown on Today.
    private var zone: ChargeZone? { (model.latestNight ?? model.lastNight)?.charge.map(ChargeZone.init(charge:)) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) { content }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        #if DEBUG
        // Screenshot runs pass `-tether.debugAnchor bottom` to open a tab scrolled to the end.
        .defaultScrollAnchor(UserDefaults.standard.string(forKey: "tether.debugAnchor") == "bottom" ? .bottom : .top)
        #endif
        .background { AuroraBackdrop(zone: zone) }
        .motionGate()
    }
}
