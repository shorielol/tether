import SwiftUI
import TetherSnapshot
import WidgetKit

/// Strap tank: today's Effort as liquid in the strap's pod, with the target's low and high marked.
struct TankFace: View {
    let entry: CanvasEntry
    let family: WidgetFamily

    private var effort: Double? { entry.today?.effort }
    private var budget: EffortBudget { EffortBudget(effort: effort, low: entry.targetLow, high: entry.targetHigh) }
    /// The waves move on a little in each timeline entry.
    private var phase: Double { Double(entry.now / 60 % 60) / 60 * 2 * .pi }

    var body: some View {
        Group {
            if family == .systemMedium {
                HStack(spacing: 16) {
                    numbers(size: 34)
                    pod.frame(width: 150)
                }
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    numbers(size: 26)
                    pod
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Effort today \(effort.map { String(format: "%.1f", $0) } ?? "not yet"). \(budget.note)")
    }

    private func numbers(size: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Eyebrow(text: "Effort today", tint: WidgetPalette.ember)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(effort.map { String(format: "%.1f", $0) } ?? "–")
                    .font(.system(size: size, weight: .heavy, design: .rounded))
                    .contentTransition(.numericText(value: effort ?? 0))
                if let low = entry.targetLow, let high = entry.targetHigh {
                    Text("/ \(low)–\(high)").font(.system(size: 12, weight: .semibold)).foregroundStyle(WidgetPalette.sub)
                }
            }
            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(budget.note).font(.system(size: 11, weight: .bold))
                .foregroundStyle(budget.state == .inside ? WidgetPalette.zone("Green") : WidgetPalette.text)
        }
        .foregroundStyle(WidgetPalette.text)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var pod: some View {
        GeometryReader { geo in
            let height = geo.size.height
            let corner = min(height, geo.size.width) * 0.34
            let fill = min(max((effort ?? 0) / 100, 0), 1)
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: corner).fill(Color.white.opacity(0.04))
                if fill > 0 {
                    Wave(phase: phase, amplitude: 3.5)
                        .fill(LinearGradient(colors: [Color(red: 1, green: 0.62, blue: 0.42), Color(red: 0.79, green: 0.34, blue: 0.16)],
                                             startPoint: .top, endPoint: .bottom))
                        .frame(height: height * fill + 4)
                }
                ForEach([entry.targetLow, entry.targetHigh].compactMap { $0 }, id: \.self) { mark in
                    DashedLine()
                        .stroke(WidgetPalette.zone("Green").opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(height: 1.5)
                        .offset(y: -height * Double(mark) / 100)
                }
            }
            .clipShape(.rect(cornerRadius: corner))
            .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Color.white.opacity(0.18), lineWidth: 2))
        }
    }
}

/// The liquid's surface: a sine wave across the top of the fill.
struct Wave: Shape {
    var phase: Double
    var amplitude: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.height))
            for step in stride(from: 0, through: rect.width, by: 2) {
                let y = amplitude + amplitude * sin(Double(step) / Double(rect.width) * 4 * .pi + phase)
                path.addLine(to: CGPoint(x: step, y: y))
            }
            path.addLine(to: CGPoint(x: rect.width, y: rect.height))
            path.closeSubpath()
        }
    }
}

struct DashedLine: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.width, y: rect.midY))
        }
    }
}
