#if DEBUG
import SwiftUI
import TetherSnapshot
import WidgetKit

/// Every widget face at its real size, for checking them against the boards without placing them on a home
/// screen. Opened with `-tether.debugWidgets YES`; `-tether.debugWidgetTime evening` picks the moment.
struct WidgetGallery: View {
    enum Moment: String, CaseIterable, Identifiable {
        case morning, afternoon, evening, night
        var id: String { rawValue }
        var hour: Double {
            switch self {
            case .morning: 8
            case .afternoon: 14.5
            case .evening: 22
            case .night: 23.75
            }
        }
    }

    @State private var moment = Moment(rawValue: UserDefaults.standard.string(forKey: "tether.debugWidgetTime") ?? "") ?? .afternoon

    private static let dayStart = Calendar.current.startOfDay(for: .now)
    private static let plan = DayPlan(day: WakeDay.key(for: dayStart.addingTimeInterval(12 * 3_600)),
                                      dayStart: Int(dayStart.timeIntervalSince1970), chargePercent: 76, zoneName: "Green",
                                      advice: "Ready for a harder day", sleepMin: 377, targetLow: 55, targetHigh: 75,
                                      sharpest: 630...780, dipMinute: 910, coffeeByMinute: 820, napWindow: nil,
                                      energy: [40, 55, 66, 72, 74, 70, 62, 55, 52, 58, 66, 72, 74, 70, 62, 52, 40, 30, 22],
                                      bedtimeAt: Int(dayStart.timeIntervalSince1970) + 23 * 3_600 + 1_200, needMin: 490,
                                      alarmAt: Int(dayStart.timeIntervalSince1970) + 31 * 3_600, alarmConfirmed: true,
                                      recentBedtimes: [true, true, false, true])
    private static let morning = MorningSnapshot(wakeDay: WakeDay.key(for: dayStart.addingTimeInterval(12 * 3_600)), savedAt: 0,
                                                 sleepMin: 377, rest: 81, charge: 76, baselineNights: 6, restingHR: 51)

    private var date: Date { Self.dayStart.addingTimeInterval(moment.hour * 3_600) }
    private var now: NowEntry { NowEntry(date: date, plan: Self.plan, morning: Self.morning) }
    private var morningEntry: MorningEntry { MorningEntry(date: date, snapshot: Self.morning) }
    /// The new widgets' entry: the sample day with Effort, history and the strap's state set for the moment.
    private var canvas: CanvasEntry {
        let sample = CanvasSample.entry(at: date)
        guard let day = sample.canvas else { return sample }
        let effort: Double = [4, 48, 63.1, 63.1][Moment.allCases.firstIndex(of: moment) ?? 0]
        let history = (1...6).map { back -> DayCanvas.Sketch in
            let start = Self.dayStart.addingTimeInterval(Double(-back) * 86_400)
            let heart: [Int?] = day.heart.enumerated().map { slot, bpm in
                guard let bpm else { return nil }
                let sway: Double = 8 * sin(Double(slot * back) / 7)
                return bpm + Int(sway)
            }
            return DayCanvas.Sketch(day: WakeDay.key(for: start.addingTimeInterval(12 * 3_600)),
                                    chargePercent: [71, 58, 44, 80, 66, 83][back - 1], zoneName: nil, heart: heart)
        }.reversed()
        let canvas = DayCanvas(day: day.day, dayStart: day.dayStart, heart: day.heart, sleep: day.sleep,
                               workouts: moment.hour >= 18.1 ? day.workouts : [], stress: day.stress, effort: effort,
                               targetLow: 55, targetHigh: 75, heardAt: Int(date.timeIntervalSince1970) - 60,
                               recording: true, history: Array(history), battery: 58, charging: moment == .night,
                               fullAt: Int(date.timeIntervalSince1970) + 61 * 60)
        return CanvasEntry(date: date, plan: sample.plan, canvas: canvas)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Picker("Moment", selection: $moment) {
                    ForEach(Moment.allCases) { Text($0.rawValue.capitalized).tag($0) }
                }
                .pickerStyle(.segmented)
                label("New · home screen")
                HStack(spacing: 16) {
                    home(.systemSmall, tint: WidgetPalette.zone("Green")) { DialFace(entry: canvas, family: .systemSmall) }
                    home(.systemSmall, tint: WidgetPalette.ember) { TankFace(entry: canvas, family: .systemSmall) }
                }
                HStack(spacing: 16) {
                    home(.systemSmall, tint: WidgetPalette.ink, second: WidgetPalette.ink) { CompanionFace(entry: canvas) }
                    edgeToEdge(.systemSmall) { AuraFace(entry: canvas, family: .systemSmall) }
                }
                home(.systemMedium, tint: WidgetPalette.zone("Green")) { DialFace(entry: canvas, family: .systemMedium) }
                home(.systemMedium, tint: ForecastFace.amber) { ForecastFace(entry: canvas, family: .systemMedium) }
                home(.systemMedium, tint: WidgetPalette.ember) { TankFace(entry: canvas, family: .systemMedium) }
                HStack(spacing: 16) {
                    home(.systemSmall, tint: ForecastFace.amber) { ForecastFace(entry: canvas, family: .systemSmall) }
                    nightStand { NightFace(entry: canvas) }
                }
                HStack(spacing: 16) {
                    home(.systemSmall, tint: BatteryFace.green) { BatteryFace(entry: canvas) }
                    Spacer()
                }
                edgeToEdge(.systemLarge) { AuraFace(entry: canvas, family: .systemLarge) }
                label("New · lock screen")
                HStack(spacing: 14) {
                    lock(76, 76) { EffortBudgetFace(entry: canvas) }
                    lock(172, 76) { BedtimeFace(entry: canvas).padding(.horizontal, 6) }
                }
                lock(172, 76) { SleepBankFace(entry: canvas).padding(.horizontal, 6) }
                label("Home screen")
                HStack(spacing: 16) {
                    home(.systemSmall, tint: WidgetPalette.zone("Green")) { ChargeFace(snapshot: morningEntry.fresh, family: .systemSmall) }
                    home(.systemSmall, tint: NowContent(entry: now).tint) { NowFace(entry: now, family: .systemSmall) }
                }
                home(.systemMedium, tint: WidgetPalette.zone("Green")) { NowFace(entry: now, family: .systemMedium) }
                HStack(spacing: 16) {
                    home(.systemSmall, tint: WidgetPalette.dusk, second: WidgetPalette.duskLight) { TonightFace(plan: Self.plan) }
                    Spacer()
                }
                label("Lock screen")
                HStack(spacing: 14) {
                    lock(76, 76) { ChargeFace(snapshot: morningEntry.fresh, family: .accessoryCircular) }
                    lock(76, 76) { SleepFace(snapshot: morningEntry.fresh) }
                    lock(76, 76) { RestingFace(snapshot: morningEntry.fresh) }
                }
                lock(172, 76) { NowFace(entry: now, family: .accessoryRectangular) }
                lock(300, 24) { ChargeFace(snapshot: morningEntry.fresh, family: .accessoryInline) }
            }
            .padding(16)
        }
        .defaultScrollAnchor(Self.anchor)
        .background(LinearGradient(colors: [Color(red: 0.17, green: 0.23, blue: 0.33), Color(red: 0.07, green: 0.09, blue: 0.12)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .foregroundStyle(.white)
    }

    /// `-tether.debugAnchor bottom` or `center` opens the gallery scrolled there.
    private static var anchor: UnitPoint {
        switch UserDefaults.standard.string(forKey: "tether.debugAnchor") {
        case "bottom": .bottom
        case "center": .center
        default: .top
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).font(.caption.weight(.bold)).textCase(.uppercase).foregroundStyle(.white.opacity(0.6))
    }

    private func home<Face: View>(_ family: WidgetFamily, tint: Color, second: Color = WidgetPalette.dusk,
                                  @ViewBuilder face: () -> Face) -> some View {
        let size = family == .systemMedium ? CGSize(width: 364, height: 170) : CGSize(width: 170, height: 170)
        return face()
            .padding(16)
            .frame(width: size.width, height: size.height)
            .background(AuraBackdropProxy(tint: tint, second: second))
            .clipShape(.rect(cornerRadius: 24))
    }

    private func edgeToEdge<Face: View>(_ family: WidgetFamily, @ViewBuilder face: () -> Face) -> some View {
        let size = family == .systemLarge ? CGSize(width: 364, height: 382) : CGSize(width: 170, height: 170)
        return face().frame(width: size.width, height: size.height).background(WidgetPalette.ink)
            .clipShape(.rect(cornerRadius: 24))
    }

    private func nightStand<Face: View>(@ViewBuilder face: () -> Face) -> some View {
        face().padding(16).frame(width: 170, height: 170).background(Color.black).clipShape(.rect(cornerRadius: 24))
    }

    private func lock<Face: View>(_ width: CGFloat, _ height: CGFloat, @ViewBuilder face: () -> Face) -> some View {
        face().frame(width: width, height: height)
            .background(Color.white.opacity(0.06), in: .rect(cornerRadius: height > 30 ? 14 : 6))
    }
}

/// The widget background, drawn in the app.
private struct AuraBackdropProxy: View {
    let tint: Color
    let second: Color
    var body: some View { AuroraWidgetBackground(tint: tint, second: second) }
}
#endif
