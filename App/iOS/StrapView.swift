import SwiftUI
import TetherCore

/// The pages the Strap sheet's rows open.
enum StrapPage: Hashable {
    case alarm, health, alert, bedtime, files, sync, charging
}

/// The strap at a glance: one status card, the alarm as one line, and a row per setting that opens its
/// own page. Anything that needs attention (a lapsing install, a declined data link) rises to the top.
struct StrapView: View {
    @Environment(AppModel.self) private var model
    @State private var pairing = false
    @State private var confirmForget = false
    @State private var pickingFolder = false
    @State private var path: [StrapPage] = []

    var body: some View {
        NavigationStack(path: $path) {
            TabScreen {
                ScreenHeader(eyebrow: "WHOOP 5.0", title: "Strap").padding(.top, 10)
                if let expiry = model.installExpiry, expiry.needsReinstallSoon || expiry.isExpired {
                    ExpiryCard(status: expiry)
                }
                if model.collector.isPaired || Self.fixture != nil {
                    if model.strapCharge?.charging == true {
                        NavigationLink(value: StrapPage.charging) { StrapStatusCard(status: status) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens charging")
                    } else {
                        StrapStatusCard(status: status)
                    }
                    StrapSyncButton()
                    SectionLabel(text: "Alarm").padding(.top, 8)
                    AlarmRow(alarm: model.collector.alarm)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        NotYet(title: "No strap paired",
                               detail: "Pair it when you have it. Your history starts at that moment.")
                        PrimaryButton("Pair your strap", fullWidth: false) { pairing = true }
                    }
                    .card()
                }
                SectionLabel(text: "Settings").padding(.top, 8)
                settings
                footer
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: StrapPage.self) { page in
                destination(page)
                    .toolbarBackground(.hidden, for: .navigationBar)
            }
        }
        .tint(TetherBrand.ember)
        .fileImporter(isPresented: $pickingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.setFolder(url) }
        }
        .sheet(isPresented: $pairing) {
            ScanStep(choose: { strap in
                model.collector.pair(with: strap.id)
                pairing = false
            })
            .padding(20)
            .presentationDetents([.large])
        }
        .confirmationDialog("Forget this strap?", isPresented: $confirmForget, titleVisibility: .visible) {
            Button("Forget and erase what it recorded", role: .destructive) {
                Task { await model.collector.forgetStrap(erase: true) }
            }
            Button("Forget, keep the data") {
                Task { await model.collector.forgetStrap(erase: false) }
            }
        } message: {
            Text(forgetMessage)
        }
    }

    private var settings: some View {
        VStack(spacing: 0) {
            if HealthSync.isAvailable {
                SettingsRow(page: .health, icon: "heart.fill", tint: Self.rose, title: "Apple Health",
                            value: model.health.isOn ? "On" : "Off")
                RowDivider()
            }
            SettingsRow(page: .alert, icon: "bell.fill", tint: TetherBrand.headsUp, title: "Out-of-touch alert",
                        value: model.gapAlerts ? "After 2 h" : "Off")
            RowDivider()
            SettingsRow(page: .bedtime, icon: "checkmark", tint: TetherBrand.good, title: "Bedtime check",
                        value: bedtimeValue.text, valueTint: bedtimeValue.tint)
            RowDivider()
            SettingsRow(page: .files, icon: "folder.fill", tint: TetherBrand.dusk, title: "Files for your Mac",
                        value: model.folderName == nil ? "Not set" : "iCloud",
                        valueTint: model.folderError == nil ? TetherBrand.sub : TetherBrand.headsUp)
            if model.collector.isPaired {
                RowDivider()
                SettingsRow(page: .sync, icon: "arrow.triangle.2.circlepath", tint: TetherBrand.text, title: "Sync details",
                            value: syncValue.text, valueTint: syncValue.tint)
            }
        }
        .glass(cornerRadius: 20)
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: 8) {
            if model.collector.isPaired {
                Button("Forget this strap", role: .destructive) { confirmForget = true }
                    .font(.subheadline)
            }
            if let expiry = model.installExpiry, !expiry.needsReinstallSoon, !expiry.isExpired {
                Text("App renews on your Mac · next by \(expiry.expires.formatted(.dateTime.day().month()))")
                    .font(.caption).foregroundStyle(TetherBrand.sub)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 12)
    }

    /// The status card's numbers, with charging from the strap's battery events.
    private var status: StrapStatus {
        var status = Self.fixture ?? StrapStatus(model.collector)
        status.charging = model.strapCharge?.charging == true
        return status
    }

    @ViewBuilder private func destination(_ page: StrapPage) -> some View {
        if page == .charging {
            StrapChargingView()
        } else {
            pageContent(page)
        }
    }

    @ViewBuilder private func pageContent(_ page: StrapPage) -> some View {
        TabScreen {
            switch page {
            case .alarm:
                ScreenHeader(eyebrow: "Strap", title: "Alarm")
                AlarmCard(alarm: model.collector.alarm)
            case .health:
                ScreenHeader(eyebrow: "Strap", title: "Apple Health")
                AppleHealthCard(health: model.health)
            case .alert:
                ScreenHeader(eyebrow: "Strap", title: "Out-of-touch alert")
                GapAlertToggle()
            case .bedtime:
                ScreenHeader(eyebrow: "Strap", title: "Bedtime check")
                BedtimeCard(items: model.bedtimeItems)
            case .files:
                ScreenHeader(eyebrow: "Strap", title: "Files for your Mac")
                FilesCard(picking: $pickingFolder)
            case .sync:
                ScreenHeader(eyebrow: "Strap", title: "Sync details")
                HistoryCard()
            case .charging:
                EmptyView()
                LiveCard()
            }
        }
    }

    /// Screenshot runs show a connected strap; release builds never do.
    private static var fixture: StrapStatus? {
        #if DEBUG
        DebugFixture.isOn ? .fixture : nil
        #else
        nil
        #endif
    }

    static let rose = Color(red: 1, green: 112 / 255, blue: 136 / 255)

    private var bedtimeValue: (text: String, tint: Color) {
        let items = model.bedtimeItems
        let warnings = items.filter { $0.status == .warn }.count
        if warnings > 0 { return (warnings == 1 ? "1 to check" : "\(warnings) to check", TetherBrand.headsUp) }
        if items.allSatisfy({ $0.status == .unknown }) { return ("–", TetherBrand.sub) }
        return ("All good", TetherBrand.sub)
    }

    private var syncValue: (text: String, tint: Color) {
        let collector = model.collector
        if case .declined = collector.dataLink { return ("Needs you", TetherBrand.headsUp) }
        if collector.lastHistoryOutcome == .saveFailed { return ("Retrying", TetherBrand.headsUp) }
        guard let last = collector.lastHistorySync else { return ("Not yet", TetherBrand.sub) }
        return (Date(timeIntervalSince1970: TimeInterval(last)).formatted(date: .omitted, time: .shortened), TetherBrand.sub)
    }
}

extension StrapView {
    fileprivate var forgetMessage: String {
        guard let pairedAt = model.collector.pairedAt else { return "Tether stops reconnecting to it." }
        let since = Date(timeIntervalSince1970: TimeInterval(pairedAt)).formatted(date: .abbreviated, time: .shortened)
        return "It has been recording since \(since). Erase that if you picked the wrong device, so your history starts with the right strap."
    }
}

private struct LiveCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let collector = model.collector
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(collector.heartRate.map(String.init) ?? "–")
                        .font(.system(size: 56, weight: .bold)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("bpm").font(.headline).foregroundStyle(TetherBrand.sub)
                }
                Spacer()
                LinkPill(link: collector.link)
            }
            .animation(.smooth, value: collector.heartRate)
            HStack {
                stat("Strap battery", collector.batteryPercent.map { "\($0)%" } ?? "–")
                Spacer()
                stat("Firmware", collector.firmware ?? "–")
                Spacer()
                stat("Last beat", lastBeat(collector.lastSampleAt))
            }
            if let error = collector.lastWriteError {
                Text("Couldn't save the last samples. Tether keeps them and tries again. (\(error))")
                    .font(.footnote).foregroundStyle(TetherBrand.headsUp)
            }
        }
        .card()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(TetherBrand.sub)
            Text(value).font(.title3.weight(.semibold)).monospacedDigit()
        }
    }

    private func lastBeat(_ ts: Int?) -> String {
        guard let ts else { return "–" }
        return Date(timeIntervalSince1970: TimeInterval(ts)).formatted(date: .omitted, time: .shortened)
    }
}

/// The strap's memory: skin temperature, motion and the minutes the phone missed. Synced on its own
/// every 5 minutes while connected; this card says where it stands, lists recent syncs and can start one.
private struct HistoryCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let collector = model.collector
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("Strap history", systemImage: "arrow.triangle.2.circlepath").font(.headline)
                Spacer()
                if collector.isSyncingHistory { ProgressView().controlSize(.small) }
            }
            Text(status(collector)).font(.subheadline).foregroundStyle(TetherBrand.sub)
                .fixedSize(horizontal: false, vertical: true)
            if collector.lastHistoryOutcome == .saveFailed {
                Text("Couldn't save the last sync. The strap keeps that data, so the next sync picks it up.")
                    .font(.footnote).foregroundStyle(TetherBrand.headsUp)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !collector.syncLog.isEmpty { SyncLogList(log: collector.syncLog) }
            if case .declined(let reason) = collector.dataLink {
                Text("iOS said: \(reason)").font(.footnote).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Try again") { collector.retryDataLink() }
                    .buttonStyle(.bordered)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func status(_ collector: LiveCollector) -> String {
        switch collector.dataLink {
        case .pairing:
            return "Accept the pairing request to let Tether read the strap's memory: skin temperature, motion and any minutes your phone missed."
        case .declined:
            return "The strap didn't accept this phone, so Tether records live heart rate only. If another device (like a Mac) is paired with the strap, forget it there first, then try again."
        case .unavailable:
            return lastSynced(collector).map { "Last synced \($0). Syncs again when the strap is connected." }
                ?? "Skin temp, motion and missed minutes, once connected."
        case .ready:
            if collector.isSyncingHistory { return "Reading the strap's memory…" }
            return lastSynced(collector).map { "Up to date as of \($0)\(rowsNote(collector))." } ?? "Connected. First sync starting."
        }
    }

    private func lastSynced(_ collector: LiveCollector) -> String? {
        collector.lastHistorySync.map {
            Date(timeIntervalSince1970: TimeInterval($0)).formatted(date: .omitted, time: .shortened)
        }
    }

    private func rowsNote(_ collector: LiveCollector) -> String {
        switch collector.lastHistoryOutcome {
        case .caughtUp(let rows)?, .timedOut(let rows)?: rows > 0 ? " · \(rows.formatted()) readings added" : ""
        default: ""
        }
    }
}

struct LinkPill: View {
    let link: LinkState

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label).font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.white.opacity(0.06), in: .capsule)
        .accessibilityElement(children: .combine)
    }

    private var label: String {
        switch link {
        case .connected: "Connected"
        case .connecting: "Connecting"
        case .reconnecting: "Reconnecting"
        case .scanning: "Searching"
        case .idle: "Not connected"
        case .bluetoothOff: "Bluetooth off"
        case .unauthorized: "No Bluetooth access"
        case .unavailable: "No Bluetooth"
        }
    }

    private var color: Color {
        switch link {
        case .connected: TetherBrand.good
        case .connecting, .reconnecting, .scanning: TetherBrand.headsUp
        case .idle, .bluetoothOff, .unauthorized, .unavailable: TetherBrand.sub
        }
    }
}

private struct BedtimeCard: View {
    let items: [BedtimeCheck.Item]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Tonight's bedtime check", systemImage: "checklist").font(.headline)
            ForEach(items) { item in
                HStack {
                    Text(item.label)
                    Spacer()
                    Text(item.state).fontWeight(.semibold).foregroundStyle(color(item.status))
                }
                .font(.subheadline)
            }
        }
        .card()
    }

    private func color(_ status: BedtimeCheck.Status) -> Color {
        switch status {
        case .ok: TetherBrand.good
        case .warn: TetherBrand.headsUp
        case .unknown: TetherBrand.sub
        }
    }
}

private struct ExpiryCard: View {
    let status: InstallExpiry.Status

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(status.needsReinstallSoon ? TetherBrand.headsUp : TetherBrand.text)
            Text("Your Mac renews this on the same Wi-Fi. History stays on the phone if it lapses.")
                .font(.subheadline).foregroundStyle(TetherBrand.sub)
        }
        .card()
    }

    private var title: String {
        if status.isExpired { return "App install has expired" }
        let date = status.expires.formatted(.dateTime.weekday(.wide).hour().minute())
        return status.daysLeft == 1 ? "App install expires tomorrow · \(date)"
            : "App install expires in \(status.daysLeft) days · \(date)"
    }
}

private struct FilesCard: View {
    @Binding var picking: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Your files", systemImage: "folder").font(.headline)
            if let name = model.folderName {
                Text("iCloud Drive / \(name)").font(.subheadline.weight(.semibold))
                Text(model.lastSavedAt.map { "Saved at \($0.formatted(date: .omitted, time: .shortened)) · your Mac reads the same folder" }
                     ?? "Saving soon")
                    .font(.caption).foregroundStyle(TetherBrand.sub)
            } else {
                Text("One file a day in iCloud Drive, for Tether on your Mac.")
                    .font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = model.folderError {
                Text(error).font(.caption).foregroundStyle(TetherBrand.headsUp)
            }
            Button(model.folderName == nil ? "Choose folder" : "Change folder") { picking = true }
                .fontWeight(.semibold)
        }
        .card()
    }
}

/// The out-of-touch notification's switch.
private struct GapAlertToggle: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Toggle(isOn: Binding(get: { model.gapAlerts }, set: { model.gapAlerts = $0 })) {
            VStack(alignment: .leading, spacing: 2) {
                Label("Tell me when the strap is out of touch", systemImage: "bell").font(.subheadline.weight(.semibold))
                Text("After two hours without it. Never at night.")
                    .font(.caption).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(TetherBrand.ember)
        .card()
    }
}

/// The latest syncs, newest first: what each fetched, and whether the time went on saving (the app)
/// or on waiting for the strap and Bluetooth.
private struct SyncLogList: View {
    let log: [StrapSyncRecord]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(text: "Recent syncs")
            ForEach(Array(log.suffix(5).reversed().enumerated()), id: \.offset) { _, record in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(Date(timeIntervalSince1970: TimeInterval(record.startedAt))
                            .formatted(date: .omitted, time: .shortened))
                        Spacer()
                        Text(Self.duration(record.seconds)).monospacedDigit()
                    }
                    .font(.subheadline.weight(.semibold))
                    Text(detail(record)).font(.caption).foregroundStyle(TetherBrand.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.top, 4)
    }

    private func detail(_ record: StrapSyncRecord) -> String {
        let fetched = record.chunks == 0 ? "Nothing new"
            : "\(record.chunks) \(record.chunks == 1 ? "chunk" : "chunks"), \(record.rows.formatted()) readings"
        let split = record.chunks == 0 ? ""
            : " · saving \(Self.duration(record.savingSeconds)), strap \(Self.duration(record.waitingSeconds))"
        let end = switch record.outcome {
        case .caughtUp: ""
        case .timedOut: " · then waited a minute for the strap to finish"
        case .saveFailed: " · couldn't save, the strap kept it"
        }
        return fetched + split + end
    }

    /// "850 ms", "12 s" or "2 m 05 s".
    static func duration(_ seconds: Double) -> String {
        if seconds < 1 { return "\(Int((seconds * 1_000).rounded())) ms" }
        if seconds < 60 { return "\(Int(seconds.rounded())) s" }
        let whole = Int(seconds.rounded())
        return String(format: "%d m %02d s", whole / 60, whole % 60)
    }
}
