import Charts
import SwiftUI
import TetherCore

/// VO₂ max, always marked rough: the number with its ± band, the week's change, a 12-week line, and
/// where it comes from. Before it can be worked out it says what unlocks it.
struct VO2Card: View {
    let reading: VO2Max.Reading
    let series: [Double?]
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("VO₂ max").font(.caption.weight(.bold)).textCase(.uppercase).tracking(1.2)
                    .foregroundStyle(TetherBrand.sub)
                Spacer()
                Text("rough · ± about \(VO2Max.uncertainty)").font(.caption).foregroundStyle(TetherBrand.sub)
            }
            switch reading {
            case .estimate(let value, _, _):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("≈ " + String(format: "%.0f", value))
                        .font(.system(size: 40, weight: .semibold, design: .rounded)).monospacedDigit()
                    Text("ml/kg/min").font(.subheadline).foregroundStyle(TetherBrand.sub)
                    Spacer()
                    if let change = VO2Max.change(series) { changeLabel(change) }
                }
                if !compact, series.compactMap({ $0 }).count >= 2 { chart }
                Text("From your best minute of hard effort and your resting heart rate. The formula comes from adult studies, so watch the trend more than the number.")
                    .font(.caption).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            case .locked(let unlock):
                Text("Do one hard effort to unlock it").font(.headline)
                Text("A minute at \(unlock) bpm or more does it: a hard run, a fast climb, a sprint finish.")
                    .font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            case .needsNights(let have):
                Text("Needs a few nights first").font(.headline)
                Text("It uses your resting heart rate from \(VO2Max.minRestingNights) nights or more. \(have) so far.")
                    .font(.subheadline).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
        .accessibilityElement(children: .combine)
    }

    private func changeLabel(_ change: Double) -> some View {
        let rounded = (change * 10).rounded() / 10
        let up = rounded > 0
        return Label(rounded == 0 ? "steady this week" : String(format: "%.1f this week", abs(rounded)),
                     systemImage: rounded == 0 ? "equal" : (up ? "arrow.up" : "arrow.down"))
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(up ? TetherBrand.good : TetherBrand.sub)
            .labelStyle(.titleAndIcon)
    }

    private var chart: some View {
        Chart {
            ForEach(Array(series.enumerated()), id: \.offset) { week, value in
                if let value {
                    LineMark(x: .value("Week", week), y: .value("VO₂ max", value))
                        .interpolationMethod(.monotone)
                        .foregroundStyle(TetherBrand.dusk)
                    if week == series.count - 1 {
                        PointMark(x: .value("Week", week), y: .value("VO₂ max", value)).foregroundStyle(TetherBrand.dusk)
                    }
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartYScale(domain: yDomain)
        .chartXScale(domain: 0...max(series.count - 1, 1))
        .frame(height: 56)
        .accessibilityHidden(true)
    }

    private var yDomain: ClosedRange<Double> {
        let values = series.compactMap { $0 }
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        return (low - 2)...(high + 2)
    }
}
