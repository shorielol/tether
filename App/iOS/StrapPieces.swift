import SwiftUI
import TetherCore

/// What the status card shows, read from the collector (or the screenshot fixture).
struct StrapStatus {
    var link: LinkState
    var heartRate: Int?
    var batteryPercent: Int?
    var lastHistorySync: Int?
    var isSyncingHistory: Bool
    /// On its charger, from the strap's battery events.
    var charging = false

    @MainActor init(_ collector: LiveCollector) {
        link = collector.link
        heartRate = collector.heartRate
        batteryPercent = collector.batteryPercent
        lastHistorySync = collector.lastHistorySync
        isSyncingHistory = collector.isSyncingHistory
    }

    init(link: LinkState, heartRate: Int?, batteryPercent: Int?, lastHistorySync: Int?, isSyncingHistory: Bool) {
        self.link = link
        self.heartRate = heartRate
        self.batteryPercent = batteryPercent
        self.lastHistorySync = lastHistorySync
        self.isSyncingHistory = isSyncingHistory
    }

    #if DEBUG
    /// For screenshot runs: a connected strap at 58%, synced two minutes ago.
    static var fixture: StrapStatus {
        StrapStatus(link: .connected, heartRate: DebugFixture.liveHeartRate, batteryPercent: 58,
                    lastHistorySync: Int(Date().timeIntervalSince1970) - 120, isSyncingHistory: false)
    }
    #endif
}

/// The Strap sheet's status: battery as a ring, whether it's on your wrist, live heart rate, last sync.
struct StrapStatusCard: View {
    let status: StrapStatus
    @State private var shown = false

    private static let ring: CGFloat = 96
    private static let lowBattery = 30

    var body: some View {
        let collector = status
        HStack(spacing: 18) {
            // While charging the ring shows a bolt and the card opens the charging sheet.
            battery(collector.batteryPercent)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    LiveDot(color: state(collector).color, pulsing: collector.link == .connected)
                    Text(state(collector).text).font(.headline)
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    HeartBeat(bpm: collector.heartRate).foregroundStyle(TetherBrand.ember)
                    Text(collector.heartRate.map(String.init) ?? "–")
                        .font(.title2.weight(.bold)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("bpm").font(.subheadline).foregroundStyle(TetherBrand.sub)
                }
                .animation(.smooth, value: collector.heartRate)
                Text(synced(collector)).font(.footnote).foregroundStyle(TetherBrand.sub)
            }
            Spacer(minLength: 0)
        }
        .padding(20)
        .glass(cornerRadius: 26)
        .entrance($shown, Motion.draw, delay: 0.1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility(collector))
    }

    private func battery(_ percent: Int?) -> some View {
        let fraction = Double(percent ?? 0) / 100
        let tint = (percent ?? 100) < Self.lowBattery ? TetherBrand.headsUp : TetherBrand.good
        return ZStack {
            Circle().stroke(TetherBrand.track, lineWidth: 8)
            Circle().trim(from: 0, to: shown ? fraction : 0)
                .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(percent.map(String.init) ?? "–").font(.title2.weight(.bold)).monospacedDigit()
                    if percent != nil { Text("%").font(.caption.weight(.semibold)).foregroundStyle(TetherBrand.sub) }
                }
                if status.charging {
                    Label("Charging", systemImage: "bolt.fill").labelStyle(.iconOnly)
                        .font(.caption.weight(.bold)).foregroundStyle(TetherBrand.good)
                } else {
                    Text("Battery").font(.caption2.weight(.bold)).textCase(.uppercase).tracking(0.8)
                        .foregroundStyle(TetherBrand.sub)
                }
            }
        }
        .frame(width: Self.ring, height: Self.ring)
    }

    private func state(_ collector: StrapStatus) -> (text: String, color: Color) {
        if collector.charging { return ("Charging", TetherBrand.good) }
        return switch collector.link {
        case .connected: (collector.heartRate == nil ? "Connected" : "On your wrist", TetherBrand.good)
        case .connecting: ("Connecting", TetherBrand.headsUp)
        case .reconnecting: ("Reconnecting", TetherBrand.headsUp)
        case .scanning: ("Looking for it", TetherBrand.headsUp)
        case .idle: ("Not connected", TetherBrand.sub)
        case .bluetoothOff: ("Bluetooth is off", TetherBrand.headsUp)
        case .unauthorized: ("No Bluetooth access", TetherBrand.headsUp)
        case .unavailable: ("No Bluetooth", TetherBrand.sub)
        }
    }

    private func synced(_ collector: StrapStatus) -> String {
        if collector.isSyncingHistory { return "Syncing now" }
        guard let last = collector.lastHistorySync else { return "Not synced yet" }
        return "Synced " + Date(timeIntervalSince1970: TimeInterval(last)).formatted(.relative(presentation: .named))
    }

    private func accessibility(_ collector: StrapStatus) -> String {
        let battery = collector.batteryPercent.map { "battery \($0) percent" } ?? "battery not read yet"
        let bpm = collector.heartRate.map { ", \($0) beats a minute" } ?? ""
        return "\(state(collector).text), \(battery)\(bpm). \(synced(collector))"
    }
}

/// A status dot that breathes while the strap is connected, still with calm motion.
private struct LiveDot: View {
    let color: Color
    let pulsing: Bool
    @Environment(\.calmMotion) private var calm
    @State private var out = false

    var body: some View {
        Circle().fill(color).frame(width: 9, height: 9)
            .background {
                if pulsing && !calm {
                    Circle().fill(color).scaleEffect(out ? 2.4 : 1).opacity(out ? 0 : 0.6)
                        .onAppear { withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) { out = true } }
                }
            }
    }
}

/// Sync now, full width, with the readings counting up while it runs. Offers to retry a declined data link.
struct StrapSyncButton: View {
    @Environment(AppModel.self) private var model
    @State private var taps = 0

    var body: some View {
        let collector = model.collector
        Button {
            taps += 1
            if case .declined = collector.dataLink { collector.retryDataLink() } else { Task { await model.syncNow() } }
        } label: {
            HStack(spacing: 8) {
                if collector.isSyncingHistory { GooeyDots() }
                Text(label(collector)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Color.white.opacity(0.08), in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .disabled(collector.isSyncingHistory || !canSync(collector))
        .opacity(canSync(collector) || collector.isSyncingHistory ? 1 : 0.5)
        .haptic(.selection, trigger: taps)
        .animation(Motion.quick, value: collector.historyProgress)
    }

    private func canSync(_ collector: LiveCollector) -> Bool {
        switch collector.dataLink {
        case .ready, .declined: true
        default: false
        }
    }

    private func label(_ collector: LiveCollector) -> String {
        if collector.isSyncingHistory {
            let rows = collector.historyProgress?.rows ?? 0
            return rows > 0 ? "Syncing · \(rows.formatted()) readings" : "Syncing"
        }
        if case .declined = collector.dataLink { return "Try the strap's memory again" }
        if case .pairing = collector.dataLink { return "Accept the pairing request" }
        return collector.dataLink == .ready ? "Sync now" : "Syncs when connected"
    }
}

/// The silent alarm in one line: the time and how it stands, with its switch. Tap for the rest.
struct AlarmRow: View {
    let alarm: AlarmKeeper
    private static let defaultHour = 7

    var body: some View {
        HStack(spacing: 12) {
            NavigationLink(value: StrapPage.alarm) {
                HStack(spacing: 12) {
                    RowIcon(symbol: "alarm.fill", tint: TetherBrand.dusk)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(time).font(.title3.weight(.bold)).monospacedDigit()
                        Text(status.text).font(.caption).foregroundStyle(status.tint)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            Toggle("Silent alarm", isOn: isOn).labelsHidden().tint(TetherBrand.ember)
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .glass(cornerRadius: 20)
    }

    private var time: String {
        guard let setting = alarm.setting, setting.isOn else { return "Off" }
        var parts = DateComponents()
        parts.hour = setting.hour
        parts.minute = setting.minute
        return (Calendar.current.date(from: parts) ?? .now).formatted(date: .omitted, time: .shortened)
    }

    private var status: (text: String, tint: Color) {
        let window = (alarm.setting?.windowMinutes ?? 0) > 0 ? "Smart window · " : ""
        return switch alarm.status {
        case .off: ("Buzzes you awake, silently", TetherBrand.sub)
        case .waitingForStrap: ("Goes to your strap when it connects", TetherBrand.sub)
        case .sending: ("Sending to your strap", TetherBrand.sub)
        case .set: (window + "on your strap ✓", TetherBrand.good)
        case .refused: ("Your strap didn't accept it", TetherBrand.headsUp)
        }
    }

    private var isOn: Binding<Bool> {
        Binding(
            get: { alarm.setting?.isOn == true },
            set: { on in
                if on {
                    alarm.set(hour: alarm.setting?.hour ?? Self.defaultHour, minute: alarm.setting?.minute ?? 0)
                } else {
                    alarm.turnOff()
                }
            })
    }
}

/// One setting: an icon, its name, how it stands, and a chevron into its page.
struct SettingsRow: View {
    let page: StrapPage
    let icon: String
    let tint: Color
    let title: String
    let value: String
    var valueTint: Color = TetherBrand.sub

    var body: some View {
        NavigationLink(value: page) {
            HStack(spacing: 12) {
                RowIcon(symbol: icon, tint: tint)
                Text(title).font(.body)
                Spacer(minLength: 8)
                Text(value).font(.subheadline).foregroundStyle(valueTint).monospacedDigit().lineLimit(1)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(TetherBrand.sub)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

struct RowIcon: View {
    let symbol: String
    let tint: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.footnote.weight(.bold))
            .foregroundStyle(tint)
            .frame(width: 30, height: 30)
            .background(tint.opacity(0.18), in: .rect(cornerRadius: 9))
            .accessibilityHidden(true)
    }
}

struct RowDivider: View {
    var body: some View {
        Divider().overlay(TetherBrand.cardStroke).padding(.leading, 58)
    }
}
