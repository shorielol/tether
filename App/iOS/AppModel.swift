import Foundation
import Observation
import TetherCore
import TetherFiles
import TetherSnapshot
import WhoopStore
import UIKit
import UserNotifications
@preconcurrency import WhoopProtocol
import WidgetKit

/// Owns the one collector for the app's lifetime and the phone-side state the screens read.
@MainActor
@Observable
final class AppModel {
    private static let onboardedKey = "tether.onboarded"
    private static let expiryReminderId = "tether.expiry"
    /// One day at one sample a second, with headroom for R-R (more than one beat a second).
    private static let dayReadLimit = 250_000
    private static let scoringInterval: TimeInterval = 15 * 60
    private static let syncInterval: TimeInterval = 15 * 60
    private static let folderKey = "tether.folder"
    private static let macSpansKey = "tether.macSpans"
    /// Mac spans older than this are no longer written into any day file.
    private static let macSpanKeepSeconds = 3 * 86_400
    /// The morning pass looks for a finished night from 04:00 until this hour.
    private static let morningEndHour = 16
    /// In the morning window, pull the strap's history at most this often (seconds).
    private static let morningHistoryInterval = 30 * 60
    private static let morningTick: Duration = .seconds(60)

    let collector: LiveCollector
    private let sink: WhoopStoreSink
    /// Today's analytics from stored samples, refreshed every 30 s while the app is open.
    private(set) var today: TodaySnapshot?
    /// Today's stress and effort in depth, computed alongside `today` from the same samples.
    private(set) var stress: StressDetail?
    private(set) var effort: EffortDetail?
    /// Today's steps from the strap's own counter; it fills in with each history sync.
    private(set) var steps: DailySteps?
    /// Today's plan as the Now widget sees it, kept here for the Now card.
    private(set) var dayPlan: DayPlan?
    /// Apple Health, both ways, when switched on.
    let health = HealthSync()
    /// VO₂ max, rough, and one estimate a week for the last 12 weeks (oldest first, nil where unknown).
    private(set) var vo2: VO2Max.Reading?
    private(set) var vo2Series: [Double?] = []
    private var vo2ReadAt: Date?
    private static let vo2Refresh: TimeInterval = 30 * 60
    static let vo2Weeks = 12
    /// Each finished day's best minute, by day start ("-1" for none), so a day is only read once.
    private static let peakDaysKey = "tether.peakHR.days"
    /// This week's goals, started from your own numbers the first time they're read.
    var goals: WeekGoals {
        get {
            if let saved = UserDefaults.standard.data(forKey: Self.goalsKey).flatMap({ try? JSONDecoder().decode(WeekGoals.self, from: $0) }) {
                return saved
            }
            return WeekGoals.defaults(needMinutes: sleepCoach?.need.totalMin, bedtimeMinute: sleepCoach?.bedtimeMinute)
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Self.goalsKey)
            goalsVersion += 1
            Task { await scheduleWeekRecap() }
        }
    }
    /// Bumped when goals change, so views reading `goals` refresh.
    private(set) var goalsVersion = 0
    /// This week's steps by day ("yyyy-MM-dd"), today included.
    private(set) var weekSteps: [String: Int] = [:]
    private static let goalsKey = "tether.goals"
    private static let weekRecapId = "tether.week.recap"

    var goalProgress: [GoalProgress] {
        _ = goalsVersion
        var steps = weekSteps
        if let total = self.steps?.total {
            steps[DayScorer.dayKey(dayStart: Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970))] = total
        }
        return goals.progress(nights: nights, todayEffort: today?.effort, stepsByDay: steps, now: .now)
    }

    /// The workout started from the + bar, if one is running.
    let workout = WorkoutSession()
    /// Days in a row with the strap on; nil until first read.
    private(set) var streak: WearStreak?
    /// The strap on its charger, from its battery events. Nil before the first read.
    private(set) var strapCharge: ChargeEstimate?
    @ObservationIgnored private let chargingCard = ChargingActivityController()
    @ObservationIgnored private var batteryReadings: [ChargeEstimate.Reading] = []
    /// When the 30-day read last ran, and which sync the recent read last saw.
    @ObservationIgnored private var batteryHistoryReadAt: Date?
    @ObservationIgnored private var batterySeenSync: Int?
    /// Past days' wear hours, re-read every few minutes since a history sync can fill them in.
    private var streakPast: (dayStart: Int, readAt: Date, hours: [Double])?
    private static let streakPastRefresh: TimeInterval = 10 * 60
    @ObservationIgnored private var todayLoop: Task<Void, Never>?
    /// Scored nights, oldest first (last 30 days).
    private(set) var nights: [NightSummary] = []
    /// Blood oxygen per night from the strap's own reading, kept after the raw records are pruned.
    private(set) var spo2Nights: [NightSpO2] = NightSpO2.load()
    /// The most recent scoring of today's night, which also carries Charge drivers.
    private(set) var latestNight: NightSummary?
    private(set) var scoredNightCount = 0
    @ObservationIgnored private var lastScoredAt: Date?
    /// The iCloud Drive folder shared with the Mac.
    private(set) var folderName: String?
    private(set) var lastSavedAt: Date?
    private(set) var folderError: String?
    @ObservationIgnored private var lastSyncAt: Date?
    @ObservationIgnored private var lastMorningPassAt: Date?
    @ObservationIgnored private var morningLoop: Task<Void, Never>?
    @ObservationIgnored private let recordingCard = RecordingActivityController()
    private(set) var profile: UserProfile?
    private(set) var onboarded: Bool
    private(set) var phoneCharging: Bool?
    private(set) var lowPowerMode = false
    private(set) var storeError: String?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(defaults: UserDefaults = .standard) {
        let sink = WhoopStoreSink(path: Self.storePath())
        self.sink = sink
        collector = LiveCollector(source: StandardHRSource(opensDataLink: true), sink: sink, defaults: defaults)
        profile = UserProfile.load(from: defaults)
        onboarded = defaults.bool(forKey: Self.onboardedKey)
        collector.startAutoFlush(every: 30)
        collector.onHistorySynced = { [weak self] outcome in
            Task { await self?.historyArrived(outcome) }
        }
        collector.onMark = { [weak self] mark, fresh in
            guard let self else { return }
            Task { await self.refreshMarks() }
            if fresh { Task { await self.markNotifier.ask(about: mark, offering: self.markLabels.recent) } }
        }
        markNotifier.onAnswer = { [weak self] mark, label in self?.setLabel(label, for: mark) }
        markNotifier.onWorkoutAnswer = { [weak self] start, sport, signature in
            self?.editWorkouts { $0.setSport(sport, for: start, signature: signature) }
        }
        collector.onStressNudge = { [weak self] in
            guard let self else { return }
            Task { await self.markNotifier.suggestBreather() }
        }
        UNUserNotificationCenter.current().delegate = markNotifier
        folderName = defaults.data(forKey: Self.folderKey).flatMap(SharedFolder.resolve)?.folder.url.lastPathComponent
        UIDevice.current.isBatteryMonitoringEnabled = true
        refreshDeviceState()
        watchDeviceState()
        startMorningLoop()
        loadRuns()
        workout.attach(self)
        #if DEBUG
        workout.startDebugIfAsked()
        #endif
    }

    var bedtimeItems: [BedtimeCheck.Item] {
        BedtimeCheck.items(.init(phoneCharging: phoneCharging,
                                 bluetoothOn: ![.bluetoothOff, .unavailable].contains(collector.link),
                                 strapBatteryPercent: collector.batteryPercent,
                                 lowPowerMode: lowPowerMode))
    }

    var baseline: BaselineProgress { BaselineProgress(scoredNights: scoredNightCount) }

    /// Last night with sleep found in it: the fresh score if it has one, else the latest stored night.
    var lastNight: NightSummary? {
        if let latestNight, latestNight.sleepStart != nil { return latestNight }
        return nights.last { $0.sleepStart != nil }
    }

    /// Last night against your normal, from the nights already loaded.
    var recovery: RecoveryDetail? { RecoveryDetail.compute(latest: lastNight, history: nights) }

    var installExpiry: InstallExpiry.Status? { InstallExpiry.current() }

    func finishOnboarding(profile: UserProfile, strap: UUID?) {
        profile.save()
        self.profile = profile
        if let strap { collector.pair(with: strap) }
        UserDefaults.standard.set(true, forKey: Self.onboardedKey)
        onboarded = true
    }

    // MARK: - Journal

    private(set) var journalEntries: [JournalEntry] = []

    private var todayKey: String { DayScorer.dayKey(dayStart: Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)) }

    /// Ask in the morning once last night's sleep has ended today, until it's answered.
    var journalDue: Bool {
        guard collector.isPaired, !journalEntries.contains(where: { $0.day == todayKey }),
              let end = lastNight?.sleepEnd else { return false }
        return Calendar.current.isDateInToday(Date(timeIntervalSince1970: TimeInterval(end)))
    }

    func saveJournal(yes: Set<JournalQuestion>) {
        let day = todayKey
        journalEntries = journalEntries.filter { $0.day != day } + JournalDay.entries(day: day, yes: yes)
        #if DEBUG
        if DebugFixture.isOn { return }
        #endif
        Task { try? await sink.saveJournal(day: day, yes: yes) }
    }

    func refreshJournal() async {
        #if DEBUG
        if DebugFixture.isOn { return }
        #endif
        let from = DayScorer.dayKey(dayStart: Int(Date.now.addingTimeInterval(-Double(Trends.longestRange) * 86_400).timeIntervalSince1970))
        if let read = try? await sink.journal(from: from, to: todayKey), read != journalEntries { journalEntries = read }
    }

    // MARK: - Marks

    let markLabels = MarkLabels(defaults: AppModel.labelDefaults)

    /// Where mark names live. Screenshot fixtures get their own store, so their sample names never
    /// reach the real one (they once did, as five "Coffee" names with no tap behind them).
    private static var labelDefaults: UserDefaults {
        #if DEBUG
        if DebugFixture.isOn, let fixture = UserDefaults(suiteName: "tether.fixture.labels") { return fixture }
        #endif
        return .standard
    }

    /// Set once the one-time sweep of names with no tap behind them has run.
    private static let orphanSweepKey = "tether.marks.orphansSwept"
    @ObservationIgnored let markNotifier = MarkNotifier()
    /// Taps on the strap in the last `marksLookback`, oldest first.
    var marks: [Int] = []
    /// Heart rate either side of each mark whose half hour after has passed.
    var markWindows: [Int: MarkWindow] = [:]
    /// Bumped when a name changes, so views re-read `markLabels`.
    private var labelsVersion = 0
    static let marksLookback = 60 * 86_400

    func label(for mark: Int) -> String? {
        _ = labelsVersion
        return markLabels.label(for: mark)
    }

    func setLabel(_ label: String, for mark: Int) {
        markLabels.set(label, for: mark)
        labelsVersion += 1
    }

    /// Deletes a mark everywhere on this phone; a resent tap from the strap stays hidden.
    func deleteMark(_ mark: Int) {
        markLabels.delete(mark)
        marks.removeAll { $0 == mark }
        markWindows[mark] = nil
        labelsVersion += 1
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["tether.mark.\(mark)"])
    }

    /// Tonight's need and bedtime, from your nights, today's effort and your alarm.
    var sleepCoach: SleepCoach? {
        var all = nights
        if let latestNight, !all.contains(where: { $0.day == latestNight.day }) { all.append(latestNight) }
        let alarm = collector.alarm.setting.flatMap { $0.isOn ? (hour: $0.hour, minute: $0.minute) : nil }
        return SleepCoach.compute(nights: all, effortYesterday: today?.effort, age: profile?.age ?? 18,
                                  wakeTarget: alarm)
    }

    private static let bedtimeReminderKey = "tether.sleep.bedtimeReminder"
    private static let bedtimeReminderId = "tether.bedtime"
    /// Minutes before bedtime the reminder goes off.
    static let bedtimeLeadMin = 30
    @ObservationIgnored private var scheduledBedtime: String?

    var bedtimeReminder: Bool = UserDefaults.standard.bool(forKey: AppModel.bedtimeReminderKey) {
        didSet {
            UserDefaults.standard.set(bedtimeReminder, forKey: Self.bedtimeReminderKey)
            scheduledBedtime = nil
            Task { await scheduleBedtimeReminder() }
        }
    }

    /// Tonight's reminder, 30 minutes before bedtime. Rescheduled only when the bedtime moves.
    func scheduleBedtimeReminder() async {
        let center = UNUserNotificationCenter.current()
        guard bedtimeReminder, let coach = sleepCoach else {
            center.removePendingNotificationRequests(withIdentifiers: [Self.bedtimeReminderId])
            scheduledBedtime = nil
            return
        }
        let calendar = Calendar.current
        var remindAt = calendar.startOfDay(for: .now).addingTimeInterval(TimeInterval((coach.bedtimeMinute - Self.bedtimeLeadMin) * 60))
        if remindAt < .now { remindAt = calendar.date(byAdding: .day, value: 1, to: remindAt) ?? remindAt }
        let key = "\(Int(remindAt.timeIntervalSince1970))-\(Int(coach.need.totalMin))"
        guard key != scheduledBedtime else { return }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        let bed = remindAt.addingTimeInterval(TimeInterval(Self.bedtimeLeadMin * 60)).formatted(date: .omitted, time: .shortened)
        content.title = "Bed by \(bed)"
        content.body = "That gets you \(DayLine.duration(coach.need.totalMin)) of sleep tonight."
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: remindAt)
        center.removePendingNotificationRequests(withIdentifiers: [Self.bedtimeReminderId])
        try? await center.add(UNNotificationRequest(identifier: Self.bedtimeReminderId, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        scheduledBedtime = key
    }

    /// Today's energy forecast, once last night's sleep ended today.
    var energyForecast: EnergyForecast? {
        var all = nights
        if let latestNight, !all.contains(where: { $0.day == latestNight.day }) { all.append(latestNight) }
        guard let end = all.compactMap(\.sleepEnd).max(),
              Calendar.current.isDateInToday(Date(timeIntervalSince1970: TimeInterval(end))) else { return nil }
        return EnergyForecast.compute(nights: all, owedSleepMin: sleepCoach?.need.owedMin ?? 0)
    }

    /// Last night's vitals against your range, and the early warning.
    var healthMonitor: HealthMonitor? { HealthMonitor.check(latest: lastNight, history: nights) }

    /// Your numbers for the coach: last night, the week before it, today, tonight and the journal.
    var coachInput: Coach.Input {
        let coach = sleepCoach
        let journal = JournalInsights.compute(entries: journalEntries, nights: nights).filter(\.clear).map(\.sentence)
        return Coach.Input(lastNight: lastNight, week: nights.filter { $0.day != lastNight?.day },
                           effortToday: today?.effort, sleepNeedMin: coach?.need.totalMin,
                           bedtimeMinute: coach?.bedtimeMinute, warning: healthMonitor?.warning, journal: journal)
    }

    /// Scores blood oxygen for the last week's nights that don't have it yet, and rescores the latest one in
    /// case the strap's history has filled in more of it since.
    func refreshSpO2() async {
        var all = nights
        if let latestNight, !all.contains(where: { $0.day == latestNight.day }) { all.append(latestNight) }
        let saved = Set(spo2Nights.map(\.day))
        let latestDay = all.compactMap { $0.sleepEnd == nil ? nil : $0.day }.max()
        var found: [NightSpO2] = []
        for night in all.suffix(7) {
            guard let start = night.sleepStart, let end = night.sleepEnd,
                  !saved.contains(night.day) || night.day == latestDay,
                  let readings = try? await sink.spo2Readings(from: start, to: end),
                  let reading = NightSpO2.compute(day: night.day, readings: readings, sleepStart: start, sleepEnd: end)
            else { continue }
            found.append(reading)
        }
        guard !found.isEmpty else { return }
        NightSpO2.save(found)
        spo2Nights = NightSpO2.load()
    }

    /// Fitness age from the last week's resting heart rate and Effort, or why it isn't shown yet.
    var fitnessAge: FitnessAge.Reading? {
        guard let profile else { return nil }
        var all = nights
        if let lastNight, !all.contains(where: { $0.day == lastNight.day }) { all.append(lastNight) }
        return FitnessAge.compute(nights: all, age: profile.age, sex: profile.sex.rawValue)
    }

    private static let healthNotifiedKey = "tether.health.lastNotifiedDay"

    /// The morning heads-up: only when the early warning is raised, at most once a day.
    private func notifyHealth(after night: NightSummary?) async {
        guard let night, let report = HealthMonitor.check(latest: night, history: nights) else { return }
        let defaults = UserDefaults.standard
        guard let notice = HealthMonitor.notification(for: report.warning, day: night.day,
                                                      lastNotifiedDay: defaults.string(forKey: Self.healthNotifiedKey))
        else { return }
        let center = UNUserNotificationCenter.current()
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.body = notice.body
        try? await center.add(UNNotificationRequest(identifier: "tether.health.\(night.day)", content: content, trigger: nil))
        defaults.set(night.day, forKey: Self.healthNotifiedKey)
    }

    var marksNeedTwoTaps: Bool {
        get { _ = labelsVersion; return markLabels.needsTwoTaps }
        set {
            markLabels.needsTwoTaps = newValue
            labelsVersion += 1
            Task { await refreshMarks() }
        }
    }

    /// Every tap read from the store, marks or not, so deleting everything leaves nothing to resurface.
    @ObservationIgnored private var storedTaps: [Int] = []

    /// Deletes every mark, named or not, and every stored tap up to now.
    func deleteAllMarks() {
        let everything = Array(Set(storedTaps + marks))
        markLabels.delete(all: everything)
        marks = []
        markWindows = [:]
        labelsVersion += 1
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: everything.map { "tether.mark.\($0)" })
    }

    /// Deletes every mark that hasn't been named.
    func clearUnnamedMarks() {
        for mark in marks where markLabels.label(for: mark) == nil { deleteMark(mark) }
    }

    var marksToday: [Int] {
        let start = Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)
        return marks.filter { $0 >= start }
    }

    /// What each name usually does, for names with enough marks behind them.
    var markEffects: [MarkEffect] {
        _ = labelsVersion
        let named = marks.compactMap { mark in markLabels.label(for: mark).map { (label: $0, mark: mark) } }
        return Dictionary(grouping: named) { $0.label.lowercased() }.values
            .compactMap { group in
                MarkEffect.compute(label: group[0].label, windows: group.compactMap { markWindows[$0.mark] })
            }
            .sorted { $0.marks > $1.marks }
    }

    func refreshMarks() async {
        #if DEBUG
        if DebugFixture.isOn { return }
        #endif
        guard let pairedAt = collector.pairedAt else { marks = []; return }
        await collector.flush()
        let now = Int(Date().timeIntervalSince1970)
        guard let taps = try? await sink.marks(from: max(pairedAt, now - Self.marksLookback), to: now) else { return }
        let asleep = nights.compactMap { night -> ClosedRange<Int>? in
            guard let start = night.sleepStart, let end = night.sleepEnd, start < end else { return nil }
            return start...end
        }
        storedTaps = taps
        if !UserDefaults.standard.bool(forKey: Self.orphanSweepKey) {
            markLabels.removeOrphans(taps: taps, in: max(pairedAt, now - Self.marksLookback)...now)
            UserDefaults.standard.set(true, forKey: Self.orphanSweepKey)
        }
        let found = markLabels.visible(MarkFilter.marks(taps: taps, twoTaps: markLabels.needsTwoTaps,
                                                        named: markLabels.named, asleep: asleep))
        if found != marks { marks = found }
        for mark in found where markWindows[mark] == nil && now >= mark + MarkWindow.afterSeconds {
            if let window = try? await sink.window(around: mark) { markWindows[mark] = window }
        }
    }

    /// One local notification a day before the signing runs out. Rescheduled on every launch and
    /// foreground, so a renewal (new expiry date) moves it automatically.
    func scheduleExpiryReminder() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.expiryReminderId])
        guard let reminder = installExpiry?.reminderDate else { return }
        guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
        let content = UNMutableNotificationContent()
        content.title = "Tether needs renewing"
        content.body = "The install runs out tomorrow. Put your iPhone on the same Wi-Fi as your Mac, or plug it in, so the Mac can renew it."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(60, reminder.timeIntervalSinceNow), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: Self.expiryReminderId, content: content, trigger: trigger))
    }

    /// Live heart rate while the strap is connected; nil otherwise, so a stale reading never shows as live.
    var liveHeartRate: Int? {
        #if DEBUG
        if let fixture = DebugFixture.liveHeartRate { return fixture }
        #endif
        return collector.link == .connected ? collector.heartRate : nil
    }

    func startTodayUpdates() {
        #if DEBUG
        if DebugFixture.isOn {
            let profile = profile
            nights = DebugFixture.nights()
            latestNight = nights.last
            scoredNightCount = nights.count
            steps = DebugFixture.steps()
            spo2Nights = DebugFixture.spo2Nights()
            let fixtureMarks = DebugFixture.marks()
            marks = fixtureMarks.map(\.ts)
            markWindows = Dictionary(uniqueKeysWithValues: fixtureMarks.compactMap { mark in mark.window.map { (mark.ts, $0) } })
            for mark in fixtureMarks { if let label = mark.label { markLabels.set(label, for: mark.ts) } }
            Task {
                let day = await Task.detached { DebugFixture.dayStreams() }.value
                apply(await Self.analyse(hr: day.hr, rr: day.rr, gravity: [], profile: profile, window: day.window,
                                         now: day.window.upperBound, edits: workoutEdits))
                publishPlan()
                if ProcessInfo.processInfo.arguments.contains("-tether.debugWorkoutPrompt"), let first = workouts.first {
                    await markNotifier.askAbout(first, offering: WorkoutPrompt.choices(for: first, learner: workoutEdits.learner))
                }
            }
            streak = WearStreak(pastHours: Array(repeating: 20, count: 11), todayHours: 9)
            vo2 = .estimate(value: 51.4, peakHR: 178, restingHR: 53)
            vo2Series = [nil, nil, nil, nil, 48.9, 49.3, 49.1, 49.8, 50.2, 50.1, 50.6, 51.4]
            return
        }
        #endif
        todayLoop?.cancel()
        lastScoredAt = nil
        todayLoop = Task { [weak self] in
            // The stored nights first: a quick read, so Today doesn't say "Learning" while scoring runs.
            await self?.loadStoredNights()
            while !Task.isCancelled {
                await self?.refreshRecordingCard(canStart: true)
                await self?.refreshCharge(canStart: true)
                await self?.refreshToday()
                await self?.refreshStreak()
                await self?.scoreNights()
                await self?.syncHealth()
                await self?.refreshVO2()
                await self?.refreshWeekSteps()
                await self?.refreshMarks()
                await self?.refreshJournal()
                await self?.refreshSpO2()
                await self?.scheduleBedtimeReminder()
                self?.publishPlan()
                await self?.scheduleGapAlert()
                await self?.syncFolder()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func stopTodayUpdates() {
        todayLoop?.cancel()
        todayLoop = nil
    }

    private struct DayAnalysis: Sendable {
        let today: TodaySnapshot
        let stress: StressDetail
        let effort: EffortDetail
        var workouts: [Workout] = []
    }

    // MARK: - Workouts

    let workoutEdits = WorkoutEdits()
    private(set) var workouts: [Workout] = []

    /// Saved runs with their routes, newest first, for the Runs screen and personal bests.
    let routes = RouteStore.onThisPhone()
    private(set) var runs: [SavedRun] = []

    func loadRuns() {
        runs = routes.all()
    }

    /// Saves a finished outdoor workout's route on the phone, then a .gpx of it in the shared folder
    /// (when one is paired), at routes/YYYY/MM/<start>.gpx.
    func saveRun(_ run: SavedRun) async {
        do {
            try routes.save(run)
        } catch {
            folderError = "Couldn't save the route on this phone: \(error.localizedDescription)"
            return
        }
        loadRuns()
        guard let data = UserDefaults.standard.data(forKey: Self.folderKey),
              let (folder, _) = SharedFolder.resolve(data) else { return }
        let gpx = GPXWriter.gpx(run.track, name: run.name)
        let path = SavedRun.gpxPath(start: run.start)
        do {
            try await Task.detached(priority: .utility) { try folder.withAccess { try folder.write(gpx, to: path) } }.value
        } catch {
            folderError = "Couldn't save the route to your folder: \(error.localizedDescription)"
        }
    }

    /// Removes a run's route from the phone. The workout itself, and any .gpx already in the shared
    /// folder, stay.
    func deleteRun(start: Int) {
        do {
            try routes.delete(start: start)
        } catch {
            folderError = "Couldn't delete the route: \(error.localizedDescription)"
        }
        loadRuns()
    }

    /// Changes a workout's type, deletes one, or adds one, then re-reads the day.
    func editWorkouts(_ change: (WorkoutEdits) -> Void) {
        change(workoutEdits)
        #if DEBUG
        if DebugFixture.isOn { startTodayUpdates(); return }
        #endif
        Task { await refreshToday() }
    }

    /// Today's summary plus the stress and effort detail, all off the main actor from one read.
    private static func analyse(hr: [HRSample], rr: [RRInterval], gravity: [GravitySample], steps: [StepSample] = [],
                                profile: UserProfile?, window: ClosedRange<Int>, now: Int,
                                edits: WorkoutEdits) async -> DayAnalysis {
        await Task.detached(priority: .utility) {
            let tz = TimeZone.current.secondsFromGMT()
            let today = TodayAnalytics.compute(hr: hr, rr: rr, gravity: gravity, profile: profile, window: window,
                                               now: now)
            let inWindow = hr.filter { window.contains($0.ts) }
            let moves = gravity.filter { window.contains($0.ts) }
            let sex = profile?.sex.rawValue ?? "male"
            let stepsInWindow = steps.filter { window.contains($0.ts) }
            let fromHR = WorkoutFinder.find(hr: inWindow, gravity: moves, steps: stepsInWindow,
                                            restingHR: today.restingHR, maxHR: today.maxHR, sex: sex)
            let walks = StepWalkFinder.find(steps: stepsInWindow, hr: inWindow, alreadyFound: fromHR,
                                            restingHR: today.restingHR, maxHR: today.maxHR, sex: sex)
            let detected = (fromHR + walks).sorted { $0.start < $1.start }
            return DayAnalysis(
                today: today,
                stress: StressDetail.compute(hr: inWindow, rr: rr.filter { window.contains($0.ts) },
                                             gravity: gravity.filter { window.contains($0.ts) }, tzOffsetSeconds: tz),
                effort: EffortDetail.compute(hr: inWindow, maxHR: today.maxHR, restingHR: today.restingHR,
                                             sex: sex, tzOffsetSeconds: tz),
                workouts: WorkoutFinder.apply(edits, to: detected, hr: inWindow, restingHR: today.restingHR,
                                              maxHR: today.maxHR, sex: sex))
        }.value
    }

    private func apply(_ analysis: DayAnalysis) {
        today = analysis.today
        stress = analysis.stress
        effort = analysis.effort
        workouts = analysis.workouts
    }

    /// Reads today's samples (from midnight, or from pairing if later) and recomputes off the main actor.
    func refreshToday() async {
        guard let pairedAt = collector.pairedAt else { today = nil; return }
        let now = Int(Date().timeIntervalSince1970)
        let start = max(Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970), pairedAt)
        guard start < now else { return }
        await collector.flush()
        guard let batch = try? await sink.readBack(from: start, to: now, limit: Self.dayReadLimit) else { return }
        let gravity = (try? await sink.gravity(from: start, to: now, limit: Self.dayReadLimit)) ?? []
        let stepReadings = (try? await sink.stepSamples(from: start, to: now)) ?? []
        apply(await Self.analyse(hr: batch.streams.hr, rr: batch.streams.rr, gravity: gravity, steps: stepReadings,
                                 profile: profile, window: start...now, now: now, edits: workoutEdits))
        let midnight = Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)
        if let counted = try? await sink.dailySteps(dayStart: midnight, now: now) { steps = counted }
        await askAboutNewWorkout(now: now)
    }

    private static let workoutQuestionsKey = "tether.workouts.ask"
    private static let askedWorkoutsKey = "tether.workouts.asked"
    private static let askedWorkoutsKept = 50

    /// On unless turned off: after a found workout, a notification asks what it was.
    var workoutQuestions: Bool = UserDefaults.standard.object(forKey: AppModel.workoutQuestionsKey) as? Bool ?? true {
        didSet { UserDefaults.standard.set(workoutQuestions, forKey: Self.workoutQuestionsKey) }
    }

    /// Asks about the newest finished workout Tether found and hasn't asked about yet.
    private func askAboutNewWorkout(now: Int) async {
        guard workoutQuestions else { return }
        let defaults = UserDefaults.standard
        let asked = (defaults.array(forKey: Self.askedWorkoutsKey) as? [Int]) ?? []
        guard let due = WorkoutPrompt.due(workouts, now: now, asked: Set(asked)) else { return }
        defaults.set(Array((asked + [due.start]).sorted().suffix(Self.askedWorkoutsKept)), forKey: Self.askedWorkoutsKey)
        await markNotifier.askAbout(due, offering: WorkoutPrompt.choices(for: due, learner: workoutEdits.learner))
    }

    /// VO₂ max from the best minute of each day (read once per finished day, today every pass) and the
    /// nights' resting heart rate. Re-run at most every half hour unless `force` (after a workout).
    func refreshVO2(force: Bool = false) async {
        guard let profile, let pairedAt = collector.pairedAt else { return }
        if !force, let vo2ReadAt, Date().timeIntervalSince(vo2ReadAt) < Self.vo2Refresh { return }
        vo2ReadAt = .now
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let weeks = Self.vo2Weeks + VO2Max.peakWeeks - 1
        let dayStarts: [Int] = (0..<(weeks * 7)).reversed().compactMap { back in
            calendar.date(byAdding: .day, value: -back, to: today).map { Int($0.timeIntervalSince1970) }
        }
        var cache = UserDefaults.standard.dictionary(forKey: Self.peakDaysKey) as? [String: Double] ?? [:]
        let todayStart = Int(today.timeIntervalSince1970)
        var peaks: [Double?] = []
        for start in dayStarts {
            let end = start + 86_399
            guard end >= pairedAt else { peaks.append(nil); continue }
            if start != todayStart, let cached = cache[String(start)] { peaks.append(cached < 0 ? nil : cached); continue }
            let peak = try? await sink.peakMinuteHR(from: max(start, pairedAt), to: end)
            if start != todayStart { cache[String(start)] = peak ?? -1 }
            peaks.append(peak)
        }
        let oldest = dayStarts.first ?? todayStart
        UserDefaults.standard.set(cache.filter { (Int($0.key) ?? 0) >= oldest }, forKey: Self.peakDaysKey)
        let weekPeaks: [Double?] = stride(from: 0, to: peaks.count, by: 7).map { peaks[$0..<min($0 + 7, peaks.count)].compactMap { $0 }.max() }
        let restingByWeek: [[Int]] = weekPeaks.indices.map { week in
            let lastDay = dayStarts[min(week * 7 + 6, dayStarts.count - 1)]
            let key = DayScorer.dayKey(dayStart: lastDay)
            return nights.filter { $0.day <= key }.compactMap(\.restingHR)
        }
        vo2Series = Array(VO2Max.series(weekPeaks: weekPeaks, restingByWeek: restingByWeek, age: profile.age).suffix(Self.vo2Weeks))
        let recentPeak = weekPeaks.suffix(VO2Max.peakWeeks).compactMap { $0 }.max()
        vo2 = VO2Max.reading(peakMinute: recentPeak, restingHRs: nights.compactMap(\.restingHR), age: profile.age)
    }

    /// Steps for each day of this week so far, for the steps goal. Past days are re-read at most every half
    /// hour (with VO₂ max); today comes from the live count.
    func refreshWeekSteps() async {
        guard collector.isPaired else { return }
        let week = WeekGoals.week(containing: .now)
        let calendar = Calendar.current
        let now = Int(Date().timeIntervalSince1970)
        var counted: [String: Int] = [:]
        for day in week.days {
            let parts = day.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
                  Int(start.timeIntervalSince1970) <= now else { continue }
            let dayStart = Int(start.timeIntervalSince1970)
            if let steps = try? await sink.dailySteps(dayStart: dayStart, now: now), steps.hasData { counted[day] = steps.total }
        }
        weekSteps = counted
        await scheduleWeekRecap()
    }

    /// Sunday at 7 PM: how the week's goals went. Rescheduled as the week fills in, so it says the latest.
    func scheduleWeekRecap() async {
        let center = UNUserNotificationCenter.current()
        let week = WeekGoals.week(containing: .now)
        guard let sunday = week.days.last.flatMap({ day -> Date? in
            let parts = day.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3 else { return nil }
            return Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 19))
        }), sunday > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = "Your week"
        content.body = goalProgress.map { "\(GoalText.title($0.kind, goals: goals)) \($0.done)/\($0.of)" }.joined(separator: " · ")
        content.userInfo = ["open": "tether://trends"]
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: sunday)
        center.removePendingNotificationRequests(withIdentifiers: [Self.weekRecapId])
        try? await center.add(UNNotificationRequest(identifier: Self.weekRecapId, content: content,
                                                    trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }

    /// Writes new nights, heart rate and workouts to Apple Health and reads the phone's steps.
    func syncHealth(force: Bool = false) async {
        await health.run(nights: nights, workouts: workouts, sink: sink, pairedAt: collector.pairedAt, force: force)
    }

    /// Days in a row with the strap on. Today is read on every pass; the past days every few minutes.
    func refreshStreak() async {
        let now = Int(Date().timeIntervalSince1970)
        let windows = WearStreak.dayWindows(endingAt: now, pastDays: WearStreak.lookbackDays)
        guard let todayWindow = windows.last else { return }
        let stale = streakPast.map { $0.dayStart != todayWindow.lowerBound || Date().timeIntervalSince($0.readAt) > Self.streakPastRefresh } ?? true
        if stale, let hours = try? await sink.wearHours(in: Array(windows.dropLast())) {
            streakPast = (todayWindow.lowerBound, .now, hours)
        }
        guard let past = streakPast, let today = try? await sink.wearHours(in: [todayWindow]).first else { return }
        streak = WearStreak(pastHours: past.hours, todayHours: today)
    }

    /// Scores every night since pairing that hasn't been scored, plus yesterday and today again (their
    /// nights may have finished since the last pass). Runs at most every 15 minutes while the app is open.
    func scoreNights() async {
        guard let pairedAt = collector.pairedAt, let profile else { return }
        if let lastScoredAt, Date().timeIntervalSince(lastScoredAt) < Self.scoringInterval { return }
        lastScoredAt = .now
        let calendar = Calendar.current
        let now = Int(Date().timeIntervalSince1970)
        let today = calendar.startOfDay(for: .now)
        let alreadyScored = Set((try? await sink.scoredDays(from: "0000-01-01", to: "9999-12-31")) ?? [])
        let historyFrom = collector.historyRescoreFrom
        var latest: NightSummary?
        var allScored = true
        for dayStart in NightsToScore.days(pairedAt: pairedAt, now: now, scored: alreadyScored,
                                           historyFrom: historyFrom, calendar: calendar) {
            if let scored = try? await sink.scoreDay(dayStart: dayStart, now: now, profile: profile) {
                latest = scored
            } else {
                allScored = false
            }
        }
        if let historyFrom, allScored { collector.historyRescored(from: historyFrom) }
        latestNight = latest
        let monthAgo = calendar.date(byAdding: .day, value: -Trends.longestRange, to: today) ?? today
        nights = (try? await sink.nights(from: DayScorer.dayKey(dayStart: Int(monthAgo.timeIntervalSince1970)),
                                         to: DayScorer.dayKey(dayStart: Int(today.timeIntervalSince1970)))) ?? nights
        scoredNightCount = (try? await sink.baselineNightCount()) ?? scoredNightCount
        publishMorning(night: latest, baselineNights: scoredNightCount)
    }

    /// Pull to sync: read the strap now and wait until it's done, or until no new readings have come for
    /// a few seconds (a strap with nothing left can take a minute to say so), then refresh Today.
    func syncNow() async {
        collector.syncHistoryNow()
        let started = Date()
        var lastRows = -1
        var lastChange = Date()
        while collector.isSyncingHistory, Date().timeIntervalSince(started) < Self.pullSyncLimit {
            let rows = collector.historyProgress?.rows ?? 0
            if rows != lastRows { lastRows = rows; lastChange = .now }
            if Date().timeIntervalSince(lastChange) > Self.pullQuietSeconds { break }
            try? await Task.sleep(for: .milliseconds(300))
        }
        await refreshToday()
        await scoreNights()
        await syncHealth(force: true)
        syncsFinished += 1
    }

    /// Bumped each time a pulled sync ends, for the success haptic.
    private(set) var syncsFinished = 0
    private static let pullSyncLimit: TimeInterval = 90
    private static let pullQuietSeconds: TimeInterval = 6

    /// The nights already scored and the baseline count, straight from the store without rescoring.
    func loadStoredNights() async {
        let today = Calendar.current.startOfDay(for: .now)
        let monthAgo = Calendar.current.date(byAdding: .day, value: -Trends.longestRange, to: today) ?? today
        if nights.isEmpty, let stored = try? await sink.nights(
            from: DayScorer.dayKey(dayStart: Int(monthAgo.timeIntervalSince1970)),
            to: DayScorer.dayKey(dayStart: Int(today.timeIntervalSince1970))) {
            nights = stored
        }
        if scoredNightCount == 0, let count = try? await sink.baselineNightCount() { scoredNightCount = count }
        // When the scorer changes, every night since pairing is scored again once, oldest first.
        if UserDefaults.standard.integer(forKey: Self.scorerVersionKey) < Self.scorerVersion,
           let pairedAt = collector.pairedAt {
            collector.requestRescore(from: pairedAt)
            UserDefaults.standard.set(Self.scorerVersion, forKey: Self.scorerVersionKey)
        }
    }

    /// Bumped when night finding or scoring changes. 2: nights found from stillness where the strap has motion.
    private static let scorerVersion = 2
    private static let scorerVersionKey = "tether.scorer.version"

    /// A history sync filled in minutes the phone missed: rescore the nights and today with them.
    private func historyArrived(_ outcome: StrapHistoryOutcome) async {
        switch outcome {
        case .caughtUp(let rows) where rows > 0, .timedOut(let rows) where rows > 0:
            lastScoredAt = nil
            lastMorningPassAt = nil
            await scoreNights()
            await refreshToday()
        default:
            break
        }
    }

    // MARK: - Lock-screen widgets

    /// Runs for the app's whole life. Overnight the strap's Bluetooth stream keeps the app alive in the
    /// background, the same way the collector's auto-flush keeps writing, so this sees the night end.
    private func startMorningLoop() {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "tether.debugMorning") {
            publishDebugMorning()
            return
        }
        #endif
        morningLoop = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refreshRecordingCard(canStart: false)
                await self?.refreshCharge(canStart: false)
                await self?.scheduleGapAlert()
                await self?.morningPass()
                self?.publishPlan()
                try? await Task.sleep(for: Self.morningTick)
            }
        }
    }

    /// From 04:00 until the afternoon, at most every 15 minutes: score this morning's night and update the
    /// widgets if its numbers changed.
    func morningPass() async {
        guard let pairedAt = collector.pairedAt, let profile else { return }
        let now = Date()
        let calendar = Calendar.current
        let hour = calendar.component(.hour, from: now)
        guard (WakeDay.boundaryHour..<Self.morningEndHour).contains(hour) else { return }
        // Mornings pull the night's history from the strap (skin temperature, motion, missed minutes).
        // When it lands, historyArrived rescores with it.
        if Int(now.timeIntervalSince1970) - (collector.lastHistorySync ?? 0) >= Self.morningHistoryInterval {
            collector.syncHistoryNow()
        }
        if let lastMorningPassAt, now.timeIntervalSince(lastMorningPassAt) < Self.scoringInterval { return }
        lastMorningPassAt = now
        let dayStart = Int(calendar.startOfDay(for: now).timeIntervalSince1970)
        guard dayStart + 86_400 > pairedAt else { return }
        await collector.flush()
        let night = try? await sink.scoreDay(dayStart: dayStart, now: Int(now.timeIntervalSince1970), profile: profile)
        let baselineNights = (try? await sink.baselineNightCount()) ?? scoredNightCount
        publishMorning(night: night, baselineNights: baselineNights)
        await notifyHealth(after: night)
    }

    private static let gapAlertsKey = "tether.gapAlerts"
    private static let gapAlertId = "tether.gap"
    @ObservationIgnored private var gapScheduledFor: Int?

    /// On unless turned off: a notification if the strap hasn't reached the phone for two hours.
    var gapAlerts: Bool = UserDefaults.standard.object(forKey: AppModel.gapAlertsKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(gapAlerts, forKey: Self.gapAlertsKey)
            Task { await scheduleGapAlert() }
        }
    }

    /// Pushes the out-of-touch notification two hours past the latest sample. If the strap goes quiet the
    /// app may be suspended, so the notification is already waiting and goes off without it.
    func scheduleGapAlert() async {
        let center = UNUserNotificationCenter.current()
        switch GapAlert.plan(lastSampleAt: collector.lastSampleAt, scheduledFor: gapScheduledFor, enabled: gapAlerts) {
        case .keep:
            return
        case .cancel:
            center.removePendingNotificationRequests(withIdentifiers: [Self.gapAlertId])
            gapScheduledFor = nil
        case .schedule(let fireAt):
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true,
                  let last = collector.lastSampleAt else { return }
            let since = Date(timeIntervalSince1970: TimeInterval(last)).formatted(date: .omitted, time: .shortened)
            let content = UNMutableNotificationContent()
            content.title = "Tether hasn't heard from your strap since \(since)"
            content.body = "Bring your phone near it. The strap keeps the missed hours and sends them across when it's back."
            content.userInfo = ["open": "tether://strap"]
            let wait = max(60, TimeInterval(fireAt) - Date().timeIntervalSince1970)
            center.removePendingNotificationRequests(withIdentifiers: [Self.gapAlertId])
            try? await center.add(UNNotificationRequest(identifier: Self.gapAlertId, content: content,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)))
            gapScheduledFor = fireAt
        }
    }

    /// Today's plan for the Now widget: Charge, the energy forecast's times, bedtime and the alarm. Reloads the
    /// widgets only when something they show moved.
    private func publishPlan() {
        let calendar = Calendar.current
        let dayStart = Int(calendar.startOfDay(for: .now).timeIntervalSince1970)
        let chargeNight = latestNight ?? lastNight
        let zone = chargeNight?.charge.map(ChargeZone.init(charge:))
        let band = zone.map(EffortTarget.band(for:))
        let forecast = energyForecast
        let coach = sleepCoach
        let alarm = collector.alarm
        var confirmed = false
        if case .set = alarm.status { confirmed = true }
        let alarmAt: Int? = alarm.setting.flatMap { setting in
            guard setting.isOn else { return nil }
            if case .set(let wake) = alarm.status { return wake }
            return StrapAlarm.nextWake(hour: setting.hour, minute: setting.minute, after: Int(Date().timeIntervalSince1970))
        }
        // A bedtime before noon is after midnight, so it belongs to tomorrow's date.
        let bedtimeAt = coach.map { dayStart + ($0.bedtimeMinute < 12 * 60 ? $0.bedtimeMinute + 1_440 : $0.bedtimeMinute) * 60 }
        let energy: [Int] = forecast.map { forecast in
            (6...24).map { hour in
                let nearest = forecast.points.min { abs($0.minute - hour * 60) < abs($1.minute - hour * 60) }
                return Int((nearest?.level ?? 0).rounded())
            }
        } ?? []
        let plan = DayPlan(day: WakeDay.key(for: .now), dayStart: dayStart,
                           chargePercent: chargeNight?.charge.map { Int($0.rounded()) }, zoneName: zone?.name,
                           advice: zone?.advice, sleepMin: lastNight?.totalSleepMin,
                           targetLow: band.map { Int($0.low) }, targetHigh: band.map { Int($0.high) },
                           sharpest: forecast?.bestWindow, dipMinute: forecast?.dipMinute,
                           coffeeByMinute: forecast?.coffeeCutoffMinute, napWindow: forecast?.napWindow, energy: energy,
                           bedtimeAt: bedtimeAt, needMin: coach?.need.totalMin, alarmAt: alarmAt,
                           alarmConfirmed: alarmAt != nil && confirmed, recentBedtimes: goals.recentBedtimes(nights),
                           needBaseMin: coach?.need.baseMin, needDebtMin: coach?.need.debtMin,
                           needEffortMin: coach?.need.effortMin)
        dayPlan = plan
        guard let store = SnapshotStore.shared() else { return }
        let planChanged = (try? store.writePlan(plan)) == true
        let canvasDue = publishCanvas(plan: plan, store: store)
        if planChanged || canvasDue { WidgetCenter.shared.reloadAllTimelines() }
    }

    private static let canvasHistoryKey = "tether.canvas.history"
    private static let reloadGateKey = "tether.widget.gate"

    /// Today drawn as data for the Day dial, Aura, the companion and the tank. Returns true when the reload
    /// gate says the widgets should redraw (something shown changed, at most every 15 minutes).
    private func publishCanvas(plan: DayPlan, store: SnapshotStore) -> Bool {
        let now = Int(Date().timeIntervalSince1970)
        let defaults = UserDefaults.standard
        let heart = DayCanvas.quarterHours((today?.minuteSeries ?? []).map { ($0.ts, $0.bpm) }, dayStart: plan.dayStart)
        var stress = [Double?](repeating: nil, count: 24)
        for hour in today?.stressHours ?? [] where (0..<24).contains(hour.hour) { stress[hour.hour] = hour.level }
        let night = latestNight ?? lastNight
        let sleep = (night?.stages ?? []).map { DayCanvas.Span(start: $0.start, end: $0.end, kind: $0.kind.rawValue) }
        let sketch = DayCanvas.Sketch(day: plan.day, chargePercent: plan.chargePercent, zoneName: plan.zoneName, heart: heart)
        let saved = defaults.data(forKey: Self.canvasHistoryKey)
            .flatMap { try? JSONDecoder().decode([DayCanvas.Sketch].self, from: $0) } ?? []
        let history = DayCanvas.rolled(saved, with: sketch)
        if let data = try? JSONEncoder().encode(history) { defaults.set(data, forKey: Self.canvasHistoryKey) }
        var heardAt = collector.lastSampleAt
        var recording = collector.link == .connected
        #if DEBUG
        if DebugFixture.isOn { heardAt = now - 30; recording = true }
        #endif
        let canvas = DayCanvas(day: plan.day, dayStart: plan.dayStart, heart: heart, sleep: sleep,
                               workouts: workouts.map { .init(start: $0.start, end: $0.end, kind: $0.kind.rawValue) },
                               stress: stress, effort: today?.effort, targetLow: plan.targetLow,
                               targetHigh: plan.targetHigh, heardAt: heardAt, recording: recording,
                               history: history.filter { $0.day != plan.day },
                               battery: strapCharge?.percent ?? collector.batteryPercent,
                               charging: strapCharge?.charging, fullAt: strapCharge?.fullAt)
        do {
            try store.writeCanvas(canvas)
        } catch {
            storeError = "Couldn't update the home-screen widgets: \(error.localizedDescription)"
            return false
        }
        let gate = defaults.data(forKey: Self.reloadGateKey)
            .flatMap { try? JSONDecoder().decode(WidgetReloadGate.self, from: $0) } ?? WidgetReloadGate()
        guard let next = gate.reload(shown: canvas.shownKey(at: now), urgent: canvas.urgentKey(at: now), now: now) else {
            return false
        }
        if let data = try? JSONEncoder().encode(next) { defaults.set(data, forKey: Self.reloadGateKey) }
        return true
    }

    private func publishMorning(night: NightSummary?, baselineNights: Int) {
        guard let store = SnapshotStore.shared() else { return }
        let decision = MorningCheck.decide(night: night, baselineNights: baselineNights, now: .now,
                                           published: store.read())
        guard case let .publish(snapshot) = decision else { return }
        do {
            try store.write(snapshot)
            WidgetCenter.shared.reloadAllTimelines()
        } catch {
            storeError = "Couldn't update the lock-screen widgets: \(error.localizedDescription)"
        }
    }

    // MARK: - Charging

    /// The last two hours of battery reports are read again after every history sync (they only arrive
    /// with one); the 30 days behind "last charge" and "typical top-up" at most every half hour.
    private static let batteryRecentSeconds = 2 * 3_600
    private static let batteryHistorySeconds = 30 * 86_400
    private static let batteryHistoryInterval: TimeInterval = 30 * 60

    /// Whether the strap is charging and when it'll be full, then the charging Live Activity to match.
    func refreshCharge(canStart: Bool) async {
        #if DEBUG
        if let fixture = DebugFixture.charge {
            strapCharge = fixture
            await chargingCard.sync(fixture, canStart: canStart)
            return
        }
        #endif
        guard collector.isPaired else {
            strapCharge = nil
            await chargingCard.end()
            return
        }
        let now = Date()
        let end = Int(now.timeIntervalSince1970)
        if batteryHistoryReadAt.map({ now.timeIntervalSince($0) >= Self.batteryHistoryInterval }) ?? true {
            if let readings = try? await sink.batteryReadings(from: end - Self.batteryHistorySeconds, to: end) {
                batteryReadings = readings
                batteryHistoryReadAt = now
                batterySeenSync = collector.lastHistorySync
            }
        } else if collector.lastHistorySync != batterySeenSync {
            let from = end - Self.batteryRecentSeconds
            if let recent = try? await sink.batteryReadings(from: from, to: end) {
                batteryReadings = batteryReadings.filter { $0.ts < from } + recent
                batterySeenSync = collector.lastHistorySync
            }
        }
        let estimate = ChargeEstimate.make(readings: batteryReadings, livePercent: collector.batteryPercent,
                                           now: end, liveRoseAt: collector.batteryRoseAt)
        strapCharge = estimate
        // On the charger, the collector reads the strap every minute so the next report arrives sooner.
        collector.strapCharging = estimate.charging
        await chargingCard.sync(estimate, canStart: canStart)
    }

    // MARK: - Recording card (Live Activity)

    /// Starts the lock-screen card when the strap is linked and the app is on screen (`canStart`), and
    /// updates it every pass. Ends it when the strap is forgotten.
    func refreshRecordingCard(canStart: Bool) async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "tether.debugRecording") {
            if canStart { recordingCard.startIfNeeded(Self.debugRecordingStatus, at: .now.addingTimeInterval(-71 * 60)) }
            return
        }
        #endif
        guard collector.isPaired else {
            if recordingCard.startedAt != nil { await recordingCard.end() }
            return
        }
        let now = Date()
        if canStart, collector.link == .connected, recordingCard.startedAt == nil {
            recordingCard.startIfNeeded(recordingStatus(since: now, now: now, captured: 0), at: now)
        }
        guard let start = recordingCard.startedAt else { return }
        await collector.flush()
        let from = Int(start.timeIntervalSince1970), to = Int(now.timeIntervalSince1970)
        let captured = (try? await sink.hrSeconds(from: from, to: to).count) ?? 0
        await recordingCard.update(recordingStatus(since: start, now: now, captured: captured))
    }

    private func recordingStatus(since start: Date, now: Date, captured: Int) -> RecordingStatus {
        RecordingStatus.make(heartRate: collector.heartRate, link: .init(collector.link), startedAt: start, now: now,
                             capturedSeconds: captured, strapBattery: collector.batteryPercent)
    }

    #if DEBUG
    /// `-tether.debugRecording YES` shows the card with fixture numbers, to check it without a strap.
    private static let debugRecordingStatus = RecordingStatus(heartRate: 57, link: .solid, missedMinutes: 0,
                                                              coveragePercent: 100, strapBattery: 58, isNight: true)

    /// `-tether.debugMorning YES` fills the widgets with fixture numbers, to check them without a strap.
    private func publishDebugMorning() {
        let snapshot = MorningSnapshot(wakeDay: WakeDay.key(for: .now), savedAt: Int(Date().timeIntervalSince1970),
                                       sleepMin: 437, rest: 81, charge: 67, baselineNights: 6, restingHR: 52,
                                       skinTempDevC: 0.3)
        try? SnapshotStore.shared()?.write(snapshot)
        publishPlan()
        WidgetCenter.shared.reloadAllTimelines()
    }
    #endif

    // MARK: - Shared folder

    /// Keeps access to the folder picked in Files, then writes to it straight away.
    func setFolder(_ url: URL) {
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        do {
            UserDefaults.standard.set(try SharedFolder.bookmark(for: url), forKey: Self.folderKey)
            folderName = url.lastPathComponent
            folderError = nil
            Task { await syncFolder(force: true) }
        } catch {
            folderError = "Couldn't keep access to that folder: \(error.localizedDescription)"
        }
    }

    /// Imports the Mac's recordings, then writes profile.md and yesterday's and today's day files.
    /// Runs at most every 15 minutes, plus whenever the app goes to the background.
    func syncFolder(force: Bool = false) async {
        guard let data = UserDefaults.standard.data(forKey: Self.folderKey),
              let (folder, stale) = SharedFolder.resolve(data) else { return }
        if stale, let fresh = try? folder.withAccess({ try SharedFolder.bookmark(for: folder.url) }) {
            UserDefaults.standard.set(fresh, forKey: Self.folderKey)
        }
        if !force, let lastSyncAt, Date().timeIntervalSince(lastSyncAt) < Self.syncInterval { return }
        lastSyncAt = .now
        guard let pairedAt = collector.pairedAt, let profile else { return }
        if await importMacRecordings(from: folder, notBefore: pairedAt) > 0 {
            lastScoredAt = nil
            await scoreNights()
        }
        let records = await dayRecords(pairedAt: pairedAt, profile: profile)
        let strapName = StandardHRSource.rememberedName()
        do {
            try await Task.detached(priority: .utility) {
                try folder.withAccess {
                    try folder.write(ProfileFile.write(profile: profile, pairedAt: pairedAt, strapName: strapName),
                                     to: ProfileFile.relativePath)
                    for record in records {
                        try folder.write(DayFile.write(record), to: DayFile.relativePath(day: record.day))
                    }
                }
            }.value
            lastSavedAt = .now
            folderError = nil
        } catch {
            folderError = "Couldn't save to your folder: \(error.localizedDescription)"
        }
    }

    private func importMacRecordings(from folder: SharedFolder, notBefore cutoff: Int) async -> Int {
        var imported = 0
        for file in folder.withAccess({ folder.pendingInbox() }) {
            do {
                let text = try folder.withAccess { try folder.read(url: file) }
                let result = try await InboxImporter.importFile(text, into: sink, notBefore: cutoff)
                imported += result.samples
                if let span = result.span { rememberMacSpan(span) }
                try folder.withAccess { try folder.markImported(file) }
            } catch {
                folderError = "Couldn't import \(file.lastPathComponent) from your Mac: \(error.localizedDescription)"
            }
        }
        return imported
    }

    private var macSpans: [ClosedRange<Int>] {
        let stored = UserDefaults.standard.array(forKey: Self.macSpansKey) as? [[Int]] ?? []
        return stored.compactMap { $0.count == 2 && $0[0] <= $0[1] ? $0[0]...$0[1] : nil }
    }

    private func rememberMacSpan(_ span: ClosedRange<Int>) {
        let cutoff = Int(Date().timeIntervalSince1970) - Self.macSpanKeepSeconds
        let kept = MacSpans.dropping(MacSpans.adding(span, to: macSpans), before: cutoff)
        UserDefaults.standard.set(kept.map { [$0.lowerBound, $0.upperBound] }, forKey: Self.macSpansKey)
    }

    /// Yesterday and today, each with what Today showed and the night that ended on it.
    private func dayRecords(pairedAt: Int, profile: UserProfile) async -> [DayRecord] {
        let calendar = Calendar.current
        let now = Int(Date().timeIntervalSince1970)
        var records: [DayRecord] = []
        for offset in [-1, 0] {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: .now)) else { continue }
            let dayStart = Int(day.timeIntervalSince1970)
            let key = DayScorer.dayKey(dayStart: dayStart)
            let start = max(dayStart, pairedAt), end = min(now, dayStart + 86_399)
            var snapshot: TodaySnapshot?
            if start < end, let batch = try? await sink.readBack(from: start, to: end, limit: Self.dayReadLimit) {
                let computed = await Task.detached(priority: .utility) {
                    TodayAnalytics.compute(hr: batch.streams.hr, rr: batch.streams.rr, profile: profile,
                                           window: start...end, now: end)
                }.value
                snapshot = computed.isEmpty ? nil : computed
            }
            let night = latestNight?.day == key ? latestNight : nights.first { $0.day == key }
            guard snapshot != nil || night != nil else { continue }
            records.append(DayRecord(day: key, savedAt: now, strapBatteryPct: offset == 0 ? collector.batteryPercent : nil,
                                     today: snapshot, night: night,
                                     macSpans: MacSpans.within(macSpans, day: dayStart...(dayStart + 86_399))))
        }
        return records
    }

    func refreshDeviceState() {
        switch UIDevice.current.batteryState {
        case .charging, .full: phoneCharging = true
        case .unplugged: phoneCharging = false
        case .unknown: phoneCharging = nil
        @unknown default: phoneCharging = nil
        }
        lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    private func watchDeviceState() {
        let names = [UIDevice.batteryStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshDeviceState() }
            }
        }
    }

    /// Application Support/Tether/tether.sqlite, created on first launch.
    private static func storePath() -> String {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Tether", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("tether.sqlite").path
    }
}
