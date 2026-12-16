import CoreLocation
import Foundation
import HealthKit
import Observation
import TetherCore

/// Apple Health, both ways, and only when switched on in the Strap sheet. Writes each night's sleep stages,
/// resting heart rate, HRV (SDNN) and breathing rate, heart rate as one reading a minute, and workouts.
/// Reads the iPhone's own steps and workouts from other apps. What to write comes from `HealthExport`;
/// `HealthLedger` remembers what was written so nothing is written twice.
@MainActor
@Observable
final class HealthSync {
    enum Setting: String, CaseIterable, Identifiable {
        case sleep, heartRate, nightly, workouts, readPhone
        var id: String { rawValue }

        var title: String {
            switch self {
            case .sleep: "Sleep stages"
            case .heartRate: "Heart rate, one a minute"
            case .nightly: "Resting heart rate, HRV, breathing"
            case .workouts: "Workouts"
            case .readPhone: "Read iPhone steps and workouts"
            }
        }
    }

    /// The metadata key every sample Tether writes carries, so it can find and replace its own.
    static let tagKey = "TetherKey"
    /// How far back heart rate is written the first time, and re-checked after that.
    static let heartRateHours = 48
    static let interval: TimeInterval = 10 * 60
    static let isAvailable = HKHealthStore.isHealthDataAvailable()

    private let store = HKHealthStore()
    private let routes = RouteStore.onThisPhone()
    private let ledger = HealthLedger()
    private let defaults: UserDefaults
    private var lastRun: Date?
    private var running = false

    /// The master switch.
    var isOn: Bool {
        didSet {
            defaults.set(isOn, forKey: "tether.health.on")
            if !isOn { ledger.reset(); lastRun = nil }
        }
    }
    private(set) var settings: Set<Setting>
    private(set) var lastWrote: Date?
    private(set) var lastError: String?
    /// Today's steps from the iPhone itself, when reading is on.
    private(set) var phoneSteps: Int?
    /// Today's workouts from other apps, when reading is on.
    private(set) var otherWorkouts: [OtherWorkout] = []

    struct OtherWorkout: Identifiable, Equatable {
        let id: UUID
        let name: String
        let app: String
        let start: Date
        let end: Date
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isOn = defaults.bool(forKey: "tether.health.on")
        let saved = defaults.stringArray(forKey: "tether.health.settings")
        settings = saved.map { Set($0.compactMap(Setting.init(rawValue:))) } ?? Set(Setting.allCases)
    }

    func isEnabled(_ setting: Setting) -> Bool { isOn && settings.contains(setting) }

    func set(_ setting: Setting, _ on: Bool) {
        settings = on ? settings.union([setting]) : settings.subtracting([setting])
        defaults.set(settings.map(\.rawValue).sorted(), forKey: "tether.health.settings")
        lastRun = nil
    }

    /// Asks once for every type; Health shows one sheet where you can untick any of them.
    func requestAccess() async -> Bool {
        guard Self.isAvailable else { lastError = "Apple Health isn't available on this device."; return false }
        do {
            try await store.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
            lastError = nil
            return true
        } catch {
            lastError = "Apple Health didn't open: \(error.localizedDescription)"
            return false
        }
    }

    /// Writes what's new and reads the phone. Runs at most every ten minutes unless `force`.
    func run(nights: [NightSummary], workouts: [Workout], sink: WhoopStoreSink, pairedAt: Int?, force: Bool = false) async {
        guard isOn, Self.isAvailable, !running else { return }
        if !force, let lastRun, Date().timeIntervalSince(lastRun) < Self.interval { return }
        running = true
        defer { running = false }
        lastRun = .now
        do {
            var wrote = false
            if isEnabled(.sleep) || isEnabled(.nightly) { wrote = try await writeNights(nights) || wrote }
            if isEnabled(.heartRate), let pairedAt { wrote = try await writeHeartRate(sink: sink, pairedAt: pairedAt) || wrote }
            if isEnabled(.workouts) { wrote = try await writeWorkouts(workouts) || wrote }
            if wrote { lastWrote = .now }
            lastError = nil
        } catch {
            lastError = "Couldn't save to Apple Health: \(error.localizedDescription)"
        }
        if isEnabled(.readPhone) { await readPhone() } else { phoneSteps = nil; otherWorkouts = [] }
    }

    // MARK: Writing

    private func writeNights(_ nights: [NightSummary]) async throws -> Bool {
        var wrote = false
        for night in nights {
            guard let export = HealthExport.night(night) else { continue }
            let key = "night.\(export.day)"
            let fingerprint = export.fingerprint + settingsMark([.sleep, .nightly])
            guard ledger.needsWrite(key, fingerprint: fingerprint) else { continue }
            var samples: [HKObject] = []
            let meta = [Self.tagKey: key]
            if isEnabled(.sleep) {
                samples += export.sleep.map {
                    HKCategorySample(type: HKCategoryType(.sleepAnalysis), value: Self.sleepValue($0.value).rawValue,
                                     start: Self.date($0.start), end: Self.date($0.end), metadata: meta)
                }
            }
            if isEnabled(.nightly) {
                samples += [Self.quantity(.restingHeartRate, export.restingHR, Self.bpm, meta),
                            Self.quantity(.heartRateVariabilitySDNN, export.hrvSDNN, .secondUnit(with: .milli), meta),
                            Self.quantity(.respiratoryRate, export.respiratoryRate, Self.bpm, meta)].compactMap { $0 }
            }
            try await replace(key, with: samples, types: [HKCategoryType(.sleepAnalysis), HKQuantityType(.restingHeartRate),
                                                         HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.respiratoryRate)])
            ledger.wrote(key, fingerprint: fingerprint)
            wrote = true
        }
        return wrote
    }

    private func writeHeartRate(sink: WhoopStoreSink, pairedAt: Int) async throws -> Bool {
        var wrote = false
        let now = Int(Date().timeIntervalSince1970)
        for window in HealthExport.hourWindows(endingAt: now, hours: Self.heartRateHours) where window.upperBound >= pairedAt {
            let key = "hr.\(window.lowerBound)"
            let fp = try await sink.hrFingerprint(from: window.lowerBound, to: window.upperBound)
            let fingerprint = "\(fp.count)-\(fp.maxTs)"
            guard fp.count > 0, ledger.needsWrite(key, fingerprint: fingerprint) else { continue }
            let batch = try await sink.readBack(from: window.lowerBound, to: window.upperBound, limit: 4_000)
            let spans = HealthExport.minuteHeartRate(batch.streams.hr.map { (ts: $0.ts, bpm: $0.bpm) })
            let meta = [Self.tagKey: key]
            let samples = spans.compactMap { Self.quantity(.heartRate, $0, Self.bpm, meta) }
            try await replace(key, with: samples, types: [HKQuantityType(.heartRate)])
            ledger.wrote(key, fingerprint: fingerprint)
            wrote = true
        }
        // Hours that fell out of the window stay in Health; forget them so the ledger doesn't grow.
        let oldest = HealthExport.hourWindows(endingAt: now, hours: Self.heartRateHours).first?.lowerBound ?? now
        for key in ledger.keys(prefix: "hr.") where (Int(key.dropFirst(3)) ?? 0) < oldest { ledger.forget(key) }
        return wrote
    }

    private func writeWorkouts(_ workouts: [Workout]) async throws -> Bool {
        var wrote = false
        let current = Set(workouts.map { "workout.\($0.start)" })
        let dayStart = Int(Calendar.current.startOfDay(for: .now).timeIntervalSince1970)
        // A workout deleted in Tether today goes from Health too.
        for key in ledger.keys(prefix: "workout.") where !current.contains(key) && (Int(key.dropFirst(8)) ?? 0) >= dayStart {
            try await replace(key, with: [], types: Self.workoutTypes)
            ledger.forget(key)
            wrote = true
        }
        for workout in workouts {
            let key = "workout.\(workout.start)"
            let route = routes.load(start: workout.start)
            // A route saved after the workout makes it write again, this time with distance and the map.
            let fingerprint = HealthExport.fingerprint(workout) + (route.map { "|route\($0.track.points.count)" } ?? "")
            guard ledger.needsWrite(key, fingerprint: fingerprint) else { continue }
            try await replace(key, with: [], types: Self.workoutTypes)
            let config = HKWorkoutConfiguration()
            config.activityType = Self.activity(workout.kind)
            let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: nil)
            try await builder.beginCollection(at: Self.date(workout.start))
            try await builder.addMetadata([Self.tagKey: key])
            if let route, let distance = Self.distanceSample(route, end: workout.end, key: key) {
                try? await builder.addSamples([distance])
            }
            try await builder.endCollection(at: Self.date(workout.end))
            let saved = try await builder.finishWorkout()
            if let route, let saved { await attachRoute(route, to: saved, key: key) }
            ledger.wrote(key, fingerprint: fingerprint)
            wrote = true
        }
        return wrote
    }

    /// The run's GPS route on the Health workout, so its map shows in Fitness and other apps. Not fatal:
    /// with Health access granted before routes existed, this fails until iOS asks again.
    private func attachRoute(_ run: SavedRun, to workout: HKWorkout, key: String) async {
        let locations = run.track.points.map { point in
            CLLocation(coordinate: CLLocationCoordinate2D(latitude: point.lat, longitude: point.lon),
                       altitude: point.altitude ?? 0, horizontalAccuracy: point.accuracy,
                       verticalAccuracy: point.altitude == nil ? -1 : 10,
                       timestamp: Date(timeIntervalSince1970: point.ts))
        }
        guard locations.count > 1 else { return }
        let builder = HKWorkoutRouteBuilder(healthStore: store, device: nil)
        do {
            try await builder.insertRouteData(locations)
            _ = try await builder.finishRoute(with: workout, metadata: [Self.tagKey: key])
        } catch {
            lastError = "Couldn't add the route to Health: \(error.localizedDescription)"
        }
    }

    static func distanceSample(_ run: SavedRun, end: Int, key: String) -> HKQuantitySample? {
        guard run.track.distance > 0 else { return nil }
        let type = run.kind == .cycle ? HKQuantityType(.distanceCycling) : HKQuantityType(.distanceWalkingRunning)
        return HKQuantitySample(type: type, quantity: HKQuantity(unit: .meter(), doubleValue: run.track.distance),
                                start: date(run.start), end: date(end), metadata: [tagKey: key])
    }

    /// Deletes what Tether wrote under `key`, then saves `samples` in its place.
    private func replace(_ key: String, with samples: [HKObject], types: [HKObjectType]) async throws {
        let predicate = HKQuery.predicateForObjects(withMetadataKey: Self.tagKey, allowedValues: [key])
        for type in types {
            _ = try await store.deleteObjects(of: type, predicate: predicate)
        }
        if !samples.isEmpty { try await store.save(samples) }
    }

    /// Part of a fingerprint, so switching a type on writes it for nights already sent.
    private func settingsMark(_ kinds: [Setting]) -> String {
        "|" + kinds.map { isEnabled($0) ? "1" : "0" }.joined()
    }

    // MARK: Reading

    private func readPhone() async {
        let start = Calendar.current.startOfDay(for: .now)
        let today = HKQuery.predicateForSamples(withStart: start, end: nil)
        let me = Bundle.main.bundleIdentifier
        let steps = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: HKQuantityType(.stepCount), predicate: today),
                                                options: .cumulativeSum)
        phoneSteps = (try? await steps.result(for: store))?.sumQuantity().map { Int($0.doubleValue(for: .count())) }
        let workouts = HKSampleQueryDescriptor(predicates: [.workout(today)], sortDescriptors: [SortDescriptor(\.startDate)])
        otherWorkouts = ((try? await workouts.result(for: store)) ?? [])
            .filter { $0.sourceRevision.source.bundleIdentifier != me }
            .map { OtherWorkout(id: $0.uuid, name: Self.name($0.workoutActivityType), app: $0.sourceRevision.source.name,
                                start: $0.startDate, end: $0.endDate) }
    }

    // MARK: Mapping

    static let bpm = HKUnit.count().unitDivided(by: .minute())

    /// Everything one workout writes, all tagged with its key, so a rewrite replaces it all.
    static let workoutTypes: [HKObjectType] = [HKWorkoutType.workoutType(), HKSeriesType.workoutRoute(),
                                                HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)]

    static var shareTypes: Set<HKSampleType> {
        [HKCategoryType(.sleepAnalysis), HKQuantityType(.heartRate), HKQuantityType(.restingHeartRate),
         HKQuantityType(.heartRateVariabilitySDNN), HKQuantityType(.respiratoryRate), HKWorkoutType.workoutType(),
         HKSeriesType.workoutRoute(), HKQuantityType(.distanceWalkingRunning), HKQuantityType(.distanceCycling)]
    }

    static var readTypes: Set<HKObjectType> {
        [HKQuantityType(.stepCount), HKWorkoutType.workoutType()]
    }

    static func date(_ epoch: Int) -> Date { Date(timeIntervalSince1970: TimeInterval(epoch)) }

    static func quantity(_ id: HKQuantityTypeIdentifier, _ span: HealthExport.Span?, _ unit: HKUnit,
                         _ meta: [String: Any]) -> HKQuantitySample? {
        guard let span else { return nil }
        return HKQuantitySample(type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: span.value),
                                start: date(span.start), end: date(span.end), metadata: meta)
    }

    static func sleepValue(_ value: HealthExport.SleepValue) -> HKCategoryValueSleepAnalysis {
        switch value {
        case .awake: .awake
        case .core: .asleepCore
        case .deep: .asleepDeep
        case .rem: .asleepREM
        case .asleep: .asleepUnspecified
        }
    }

    static func activity(_ kind: Workout.Kind) -> HKWorkoutActivityType {
        switch kind {
        case .walk: .walking
        case .hike: .hiking
        case .run: .running
        case .strength: .traditionalStrengthTraining
        case .cycle: .cycling
        case .intervals: .highIntensityIntervalTraining
        case .ballSport: .other
        case .machine: .mixedCardio
        case .ski: .downhillSkiing
        case .other: .other
        }
    }

    static func name(_ type: HKWorkoutActivityType) -> String {
        switch type {
        case .walking: "Walk"
        case .running: "Run"
        case .cycling: "Ride"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength"
        case .swimming: "Swim"
        case .yoga: "Yoga"
        case .hiking: "Hike"
        case .soccer: "Football"
        case .basketball: "Basketball"
        case .tennis: "Tennis"
        case .cricket: "Cricket"
        default: "Workout"
        }
    }
}
