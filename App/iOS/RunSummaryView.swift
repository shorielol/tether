import Charts
import SwiftUI
import TetherCore

/// A finished run: the route coloured by heart-rate zone, the headline numbers, splits, and a pace and
/// heart-rate chart that moves a marker along the map as you scrub. Shown right after a run, and as
/// the run's page from history.
struct RunSummaryView: View {
    @Environment(AppModel.self) private var model
    let run: SavedRun
    /// Present right after finishing: Effort added and time in zones come from the live workout.
    var summary: WorkoutSummary?
    var onDone: (() -> Void)?

    @State private var scrubbed: Double?
    @State private var gpxFile: URL?

    private var maxHR: Int { model.today?.maxHR ?? model.profile?.maxHR ?? 190 }
    private var track: RunTrack { run.track }

    var body: some View {
        let samples = track.samples(every: 10)
        let marker = scrubbed.flatMap { time in samples.min { abs($0.elapsed - time) < abs($1.elapsed - time) } }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                RouteMap(runs: track.zoneRuns(maxHR: maxHR), follows: false, showsYou: false, marker: marker?.point)
                    .frame(height: 300)
                    .clipShape(.rect(cornerRadius: 28))
                    .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(TetherBrand.cardStroke))
                newBests
                headline
                if !track.splits.isEmpty { SplitBars(splits: track.splits, maxHR: maxHR).card() }
                if samples.count > 2 { PaceHeartChart(samples: samples, scrubbed: $scrubbed, marker: marker).card() }
                if let summary { ZoneStrip(seconds: summary.zoneSeconds) }
                buttons
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        #if DEBUG
        .defaultScrollAnchor(UserDefaults.standard.string(forKey: "tether.debugAnchor") == "bottom" ? .bottom : .top)
        #endif
        .task(id: run.start) { gpxFile = writeGPX() }
    }

    @ViewBuilder private var newBests: some View {
        let earned = PersonalBests.newBests(for: run.start, in: model.runs.map { (start: $0.start, track: $0.track) })
        if !earned.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "star.fill")
                Text("New best · " + earned.map(\.rawValue).joined(separator: " · "))
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(TetherBrand.ember)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(TetherBrand.ember.opacity(0.12), in: .capsule)
            .overlay(Capsule().strokeBorder(TetherBrand.ember.opacity(0.5)))
            .accessibilityElement(children: .combine)
        }
    }

    private var headline: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date(timeIntervalSince1970: TimeInterval(run.start)).formatted(.dateTime.weekday(.wide).day().month().hour().minute()))
                    .font(.footnote.weight(.semibold)).textCase(.uppercase).tracking(0.6).foregroundStyle(TetherBrand.sub)
                Text(run.name).font(.largeTitle.bold())
            }
            HStack(alignment: .firstTextBaseline) {
                BigStat(value: RunFormat.kilometres(track.distance), unit: "km")
                Spacer()
                BigStat(value: RunFormat.duration(Int(track.movingSeconds)), unit: "moving")
                Spacer()
                BigStat(value: RunFormat.pace(track.averagePace), unit: "/km")
                    .accessibilityLabel("Average pace " + RunFormat.spokenPace(track.averagePace))
            }
            Divider().overlay(TetherBrand.track)
            HStack {
                SmallStat(label: "Avg heart rate", value: averageBPM.map { "\($0) bpm" } ?? "–")
                Spacer()
                SmallStat(label: "Effort", value: summary?.effortAdded.map { String(format: "+%.1f", $0) } ?? "–")
                Spacer()
                SmallStat(label: "Climb", value: "\(Int(track.elevationGain.rounded())) m")
            }
        }
        .card()
    }

    private var averageBPM: Int? {
        if let bpm = summary?.averageBPM { return bpm }
        let beats = track.points.compactMap(\.bpm)
        return beats.isEmpty ? nil : beats.reduce(0, +) / beats.count
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            if let gpxFile {
                ShareLink(item: gpxFile) {
                    Label("Share .gpx", systemImage: "square.and.arrow.up").fontWeight(.semibold)
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.glass)
            }
            if let onDone { PrimaryButton("Done", action: onDone) }
        }
        .padding(.top, 4)
    }

    /// The .gpx goes to a temporary file named after the run, ready for the share sheet.
    private func writeGPX() -> URL? {
        let name = run.name.replacingOccurrences(of: "/", with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(name).gpx")
        do {
            try GPXWriter.gpx(track, name: run.name).write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}

private struct BigStat: View {
    let value: String
    let unit: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(value).font(.system(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(unit).font(.caption).foregroundStyle(TetherBrand.sub)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SmallStat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(TetherBrand.sub)
            Text(value).font(.headline).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}

/// One bar per kilometre. Length is speed, so the fastest km is the longest bar; colour is that km's
/// average heart-rate zone. The fastest gets a star.
private struct SplitBars: View {
    let splits: [RunSplit]
    let maxHR: Int

    var body: some View {
        let fastest = splits.map(\.seconds).min() ?? 1
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: "Splits")
                Spacer()
                Text("pace · bpm").font(.caption).foregroundStyle(TetherBrand.sub)
            }
            ForEach(splits, id: \.index) { split in
                let zone = split.averageBPM.map { TodayAnalytics.zone(bpm: $0, maxHR: maxHR) } ?? 0
                HStack(spacing: 10) {
                    Text("\(split.index)").font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(TetherBrand.sub).frame(width: 18, alignment: .leading)
                    GeometryReader { geo in
                        Capsule().fill(TetherBrand.zone(max(zone, 1)))
                            .frame(width: max(geo.size.width * fastest / split.seconds, 12))
                    }
                    .frame(height: 10)
                    Text(RunFormat.pace(split.seconds)).font(.subheadline.weight(.semibold)).monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                    Text(split.averageBPM.map(String.init) ?? "–").font(.subheadline).monospacedDigit()
                        .foregroundStyle(TetherBrand.sub).frame(width: 32, alignment: .trailing)
                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(TetherBrand.ember)
                        .opacity(split.seconds == fastest && splits.count > 1 ? 1 : 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Kilometre \(split.index), \(RunFormat.spokenPace(split.seconds)), "
                    + (split.averageBPM.map { "\($0) bpm, \(TetherBrand.zoneNames[zone])" } ?? "no heart rate")
                    + (split.seconds == fastest && splits.count > 1 ? ", fastest" : ""))
            }
        }
    }
}

/// Pace above heart rate on one time axis. Press and drag to read a moment; the map's marker follows.
/// Pace is drawn with faster at the top.
private struct PaceHeartChart: View {
    let samples: [RunSample]
    @Binding var scrubbed: Double?
    let marker: RunSample?

    var body: some View {
        let paces = samples.compactMap(\.pace)
        let fastest = (paces.min() ?? 240) - 15
        let slowest = min((paces.max() ?? 480) + 15, 900)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel(text: "Pace & heart rate")
                Spacer()
                Text(readout).font(.caption.weight(.semibold)).monospacedDigit().foregroundStyle(TetherBrand.sub)
            }
            Chart {
                ForEach(samples, id: \.elapsed) { sample in
                    if let pace = sample.pace {
                        LineMark(x: .value("Time", sample.elapsed), y: .value("Pace", min(pace, slowest)))
                            .foregroundStyle(TetherBrand.text)
                            .interpolationMethod(.monotone)
                    }
                }
                if let marker { RuleMark(x: .value("Time", marker.elapsed)).foregroundStyle(TetherBrand.sub) }
            }
            .chartYScale(domain: [slowest, fastest])
            .chartXAxis(.hidden)
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(TetherBrand.track)
                AxisValueLabel { if let pace = value.as(Double.self) { Text(RunFormat.pace(pace)) } }
            } }
            .frame(height: 110)
            .scrubbable($scrubbed)
            Chart {
                ForEach(samples, id: \.elapsed) { sample in
                    if let bpm = sample.bpm {
                        LineMark(x: .value("Time", sample.elapsed), y: .value("Heart rate", bpm))
                            .foregroundStyle(TetherBrand.ember)
                            .interpolationMethod(.monotone)
                    }
                }
                if let marker { RuleMark(x: .value("Time", marker.elapsed)).foregroundStyle(TetherBrand.sub) }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisValueLabel { if let seconds = value.as(Double.self) { Text(RunFormat.duration(Int(seconds))) } }
            } }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(TetherBrand.track); AxisValueLabel()
            } }
            .frame(height: 90)
            .scrubbable($scrubbed)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Pace and heart rate over the run")
    }

    private var readout: String {
        guard let marker else { return "Hold to scrub" }
        let bpm = marker.bpm.map { " · \($0) bpm" } ?? ""
        return RunFormat.duration(Int(marker.elapsed)) + " · " + RunFormat.pace(marker.pace) + " /km" + bpm
    }
}
