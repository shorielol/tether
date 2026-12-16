import Charts
import SwiftUI
import TetherCore

/// Every saved run: personal bests on top, kilometres per week, then the list. Each opens its summary.
struct RunsView: View {
    @Environment(AppModel.self) private var model
    /// The start of the run being shown; runs are identified by their start.
    @State private var opened: Int?
    @State private var deleting: SavedRun?

    private var maxHR: Int { model.today?.maxHR ?? model.profile?.maxHR ?? 190 }

    var body: some View {
        let runs = model.runs
        TabScreen {
            ScreenHeader(eyebrow: runs.isEmpty ? "History" : "\(runs.count) saved", title: "Runs")
            if runs.isEmpty {
                EmptyRuns().card()
            } else {
                BestsBoard(runs: runs) { start in opened = start }
                WeeksCard(runs: runs).card()
                VStack(spacing: 0) {
                    ForEach(runs) { run in
                        Button { opened = run.start } label: { RunRow(run: run, maxHR: maxHR) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete route", systemImage: "trash", role: .destructive) { deleting = run }
                            }
                        if run.id != runs.last?.id { Divider().overlay(TetherBrand.cardStroke) }
                    }
                }
                .card(padding: 14)
            }
        }
        .navigationDestination(item: $opened) { start in
            if let run = model.runs.first(where: { $0.start == start }) {
                RunSummaryView(run: run).background(TetherBrand.ink)
            }
        }
        .confirmationDialog("Delete this route?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { run in
            Button("Delete route", role: .destructive) { model.deleteRun(start: run.start) }
        } message: { _ in
            Text("The map, splits and pace go. The workout stays in your day, and any .gpx you exported stays too.")
        }
    }
}

/// The Today card: the last run's shape and numbers, and this week's count.
struct RunsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let week = RunWeeks.make(model.runs.map { (start: $0.start, metres: $0.track.distance) }, weeks: 1, now: .now).first
        HStack(spacing: 14) {
            if let last = model.runs.first {
                RouteShape(points: last.track.points).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel(text: "Runs")
                    Text("\(RunFormat.kilometres(last.track.distance)) km · \(RunFormat.pace(last.track.averagePace)) /km")
                        .font(.headline).monospacedDigit()
                    Text(last.name + " · " + Self.when(last.start)).font(.subheadline).foregroundStyle(TetherBrand.sub)
                }
            } else {
                Image(systemName: "figure.run").font(.title2).foregroundStyle(TetherBrand.sub).frame(width: 56, height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    SectionLabel(text: "Runs")
                    Text("Your first run draws here").font(.headline)
                    Text("Start one from the + bar.").font(.subheadline).foregroundStyle(TetherBrand.sub)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 6) {
                DetailChevron()
                if let week, week.runs > 0 {
                    Text("\(week.runs) this week").font(.caption).foregroundStyle(TetherBrand.sub)
                }
            }
        }
        .card(padding: 14)
    }

    static func when(_ start: Int) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(start))
        return Calendar.current.isDateInToday(date) ? "Today" : date.formatted(.dateTime.weekday(.abbreviated).day().month())
    }
}

/// A route's outline scaled into a box, drawn in its own shape so a list needs no map tiles.
struct RouteShape: View {
    let points: [TrackPoint]

    var body: some View {
        Canvas { context, size in
            guard let path = Self.path(points, in: CGRect(origin: .zero, size: size).insetBy(dx: 6, dy: 6)) else { return }
            context.stroke(path, with: .color(TetherBrand.ember),
                           style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .background(TetherBrand.track.opacity(0.6), in: .rect(cornerRadius: 12))
        .accessibilityHidden(true)
    }

    /// Longitude is squeezed by cos(latitude) so the shape keeps its real proportions.
    static func path(_ points: [TrackPoint], in rect: CGRect) -> Path? {
        guard let first = points.first, points.count > 1 else { return nil }
        let squeeze = cos(first.lat * .pi / 180)
        let xs = points.map { $0.lon * squeeze }, ys = points.map(\.lat)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return nil }
        let span = max(maxX - minX, maxY - minY, 1e-6)
        let scale = min(rect.width, rect.height) / span
        let offsetX = rect.minX + (rect.width - (maxX - minX) * scale) / 2
        let offsetY = rect.minY + (rect.height - (maxY - minY) * scale) / 2
        var path = Path()
        for (index, (x, y)) in zip(xs, ys).enumerated() {
            let point = CGPoint(x: offsetX + (x - minX) * scale, y: offsetY + (maxY - y) * scale)
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        return path
    }
}

/// Fastest 1K, 5K, 10K and the longest run; each opens the run it came from.
private struct BestsBoard: View {
    let runs: [SavedRun]
    let open: (Int) -> Void

    var body: some View {
        let bests = PersonalBests(runs: runs.map { (start: $0.start, track: $0.track) })
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            tile("Fastest 1K", bests.oneK.map { RunFormat.duration(Int($0.seconds.rounded())) }, bests.oneK?.start)
            tile("Fastest 5K", bests.fiveK.map { RunFormat.duration(Int($0.seconds.rounded())) }, bests.fiveK?.start)
            tile("Fastest 10K", bests.tenK.map { RunFormat.duration(Int($0.seconds.rounded())) }, bests.tenK?.start)
            tile("Longest", bests.longest.map { RunFormat.kilometres($0.metres) + " km" }, bests.longest?.start)
        }
    }

    private func tile(_ title: String, _ value: String?, _ start: Int?) -> some View {
        Button { if let start { open(start) } } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(TetherBrand.sub)
                Text(value ?? "–").font(.system(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(value == nil ? TetherBrand.sub : TetherBrand.text)
                Text(start.map(RunsCard.when) ?? "Not yet").font(.caption).foregroundStyle(TetherBrand.sub)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(padding: 14)
        }
        .buttonStyle(.plain)
        .disabled(start == nil)
        .accessibilityElement(children: .combine)
    }
}

/// Twelve weeks of kilometres, this week in ember, with this month's totals above.
private struct WeeksCard: View {
    let runs: [SavedRun]

    var body: some View {
        let weeks = RunWeeks.make(runs.map { (start: $0.start, metres: $0.track.distance) }, weeks: 12, now: .now)
        let month = runs.filter { Calendar.current.isDate(Date(timeIntervalSince1970: TimeInterval($0.start)), equalTo: .now, toGranularity: .month) }
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(text: "This month")
            HStack(alignment: .firstTextBaseline, spacing: 22) {
                total(RunFormat.kilometres(month.reduce(0) { $0 + $1.track.distance }), "km")
                total("\(month.count)", month.count == 1 ? "run" : "runs")
                total(RunFormat.duration(Int(month.reduce(0) { $0 + $1.track.movingSeconds })), "moving")
            }
            Chart(weeks, id: \.start) { week in
                BarMark(x: .value("Week", week.start, unit: .weekOfYear), y: .value("km", week.metres / 1_000), width: .ratio(0.6))
                    .foregroundStyle(week.start == weeks.last?.start ? TetherBrand.ember : TetherBrand.bone.opacity(0.55))
                    .clipShape(.rect(cornerRadius: 3))
            }
            .chartXAxis { AxisMarks(values: .stride(by: .weekOfYear, count: 4)) { _ in
                AxisValueLabel(format: .dateTime.day().month(.abbreviated))
            } }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisGridLine().foregroundStyle(TetherBrand.track); AxisValueLabel()
            } }
            .frame(height: 120)
            .accessibilityLabel("Kilometres per week, last 12 weeks")
        }
    }

    private func total(_ value: String, _ unit: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value).font(.title2.weight(.bold)).monospacedDigit()
            Text(unit).font(.subheadline).foregroundStyle(TetherBrand.sub)
        }
    }
}

private struct RunRow: View {
    let run: SavedRun
    let maxHR: Int

    var body: some View {
        let beats = run.track.points.compactMap(\.bpm)
        let bpm = beats.isEmpty ? nil : beats.reduce(0, +) / beats.count
        HStack(spacing: 12) {
            RouteShape(points: run.track.points).frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(run.name).font(.subheadline.weight(.semibold))
                Text(RunsCard.when(run.start)).font(.caption).foregroundStyle(TetherBrand.sub)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(RunFormat.kilometres(run.track.distance)) km").font(.subheadline.weight(.semibold)).monospacedDigit()
                HStack(spacing: 6) {
                    Text("\(RunFormat.pace(run.track.averagePace)) /km")
                    if let bpm {
                        Circle().fill(TetherBrand.zone(max(TodayAnalytics.zone(bpm: bpm, maxHR: maxHR), 1))).frame(width: 6, height: 6)
                        Text("\(bpm)")
                    }
                }
                .font(.caption).monospacedDigit().foregroundStyle(TetherBrand.sub)
            }
        }
        .padding(.vertical, 8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the run")
    }
}

/// No runs yet: a faint line draws itself where the first route will go.
private struct EmptyRuns: View {
    @Environment(\.calmMotion) private var calm
    @State private var drawn: CGFloat = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Path { path in
                path.move(to: CGPoint(x: 10, y: 70))
                path.addCurve(to: CGPoint(x: 150, y: 30), control1: CGPoint(x: 60, y: 90), control2: CGPoint(x: 90, y: 0))
                path.addCurve(to: CGPoint(x: 290, y: 50), control1: CGPoint(x: 210, y: 60), control2: CGPoint(x: 240, y: 90))
            }
            .trim(from: 0, to: calm ? 1 : drawn)
            .stroke(TetherBrand.sub.opacity(0.5), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [1, 8]))
            .frame(height: 90)
            Text("Your first run draws here").font(.headline)
            Text("Start a run, walk, hike or ride from the + bar. Tether uses your phone's GPS for the route and the strap for heart rate.")
                .font(.subheadline).foregroundStyle(TetherBrand.sub).fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { withAnimation(.easeInOut(duration: 1.6)) { drawn = 1 } }
    }
}
