import SwiftUI
import TetherSnapshot
import WidgetKit

/// Strap battery (home screen, small): the pod with the charge as green liquid. On the charger it shows a
/// bolt and when it'll be full; when it's low it says to charge it.
struct BatteryFace: View {
    let entry: CanvasEntry

    static let green = Color(red: 127 / 255, green: 214 / 255, blue: 168 / 255)
    static let lowPercent = 30

    private var battery: Int? { entry.canvas?.battery }
    private var charging: Bool { entry.canvas?.charging == true }
    private var phase: Double { Double(entry.now / 60 % 60) / 60 * 2 * .pi }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: charging ? "Strap · charging" : "Strap battery", tint: tint)
            GeometryReader { geo in
                let corner = geo.size.height * 0.36
                let fill = min(max(Double(battery ?? 0) / 100, 0), 1)
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: corner).fill(Color.white.opacity(0.05))
                    if fill > 0 {
                        Wave(phase: phase, amplitude: 3)
                            .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                            .frame(height: geo.size.height * fill + 3)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 1) {
                        if charging { Image(systemName: "bolt.fill").font(.system(size: 15, weight: .bold)) }
                        Text(battery.map(String.init) ?? "–").font(.system(size: 30, weight: .heavy, design: .rounded))
                            .contentTransition(.numericText(value: Double(battery ?? 0)))
                        if battery != nil { Text("%").font(.system(size: 13, weight: .heavy)) }
                    }
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
                    .frame(maxHeight: .infinity)
                }
                .clipShape(.rect(cornerRadius: corner))
                .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(Color.white.opacity(0.2), lineWidth: 1.5))
            }
            Text(line).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(WidgetPalette.text.opacity(0.85))
                .lineLimit(1).minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Strap battery \(battery.map { "\($0) percent" } ?? "not read yet"). \(line)")
    }

    private var tint: Color {
        if charging { return Self.green }
        return (battery ?? 100) < Self.lowPercent ? WidgetPalette.ember : Self.green
    }

    private var line: String {
        if charging {
            if (battery ?? 0) >= 100 { return "Full" }
            return entry.canvas?.fullAt.map { "Full around \(WidgetClock.time($0))" } ?? "On its charger"
        }
        guard let battery else { return "Not read yet" }
        return battery < Self.lowPercent ? "Charge it today" : "On your wrist"
    }
}
