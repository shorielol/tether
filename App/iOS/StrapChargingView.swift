import SwiftUI
import TetherCore

/// The strap on its charger: the pod filling with liquid to the battery level, with slow waves and rising
/// bubbles, the percentage rolling digit by digit, when it'll be full, and what pauses while it charges.
struct StrapChargingView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let charge = model.strapCharge
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(eyebrow: "Strap · on the charger", title: title(charge))
                    .padding(.top, 24)
                ChargingPod(percent: charge?.percent, charging: charge?.charging == true)
                    .frame(height: 150)
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                VStack(spacing: 4) {
                    Text(fullLine(charge)).font(.headline)
                    if let gained = charge?.gainedInWindow {
                        Text("+\(Int(gained.rounded()))% in the last 20 minutes").font(.footnote)
                            .foregroundStyle(TetherBrand.sub)
                    }
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                pauseNote
                history(charge)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(TetherBrand.ink)
        .foregroundStyle(TetherBrand.text)
    }

    private func title(_ charge: ChargeEstimate?) -> String {
        guard let charge, charge.charging else { return "Not charging" }
        return charge.isFull ? "Full" : "Charging"
    }

    private func fullLine(_ charge: ChargeEstimate?) -> String {
        guard let charge, charge.charging else { return "Put the strap on its charger to fill it." }
        if charge.isFull { return "Full. Back on your wrist when you're ready." }
        guard let full = charge.fullAt else { return "Full around –" }
        return "Full around " + Date(timeIntervalSince1970: TimeInterval(full)).formatted(date: .omitted, time: .shortened)
    }

    private var pauseNote: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "waveform.path.ecg").foregroundStyle(TetherBrand.dusk).padding(.top, 2)
            VStack(alignment: .leading, spacing: 3) {
                Text("Heart rate pauses while it charges.").font(.subheadline.weight(.semibold))
                Text(pauseDetail).font(.subheadline).foregroundStyle(TetherBrand.sub)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .glass(cornerRadius: 20)
    }

    private var pauseDetail: String {
        let since = model.collector.lastSampleAt.map {
            " stop at " + Date(timeIntervalSince1970: TimeInterval($0)).formatted(date: .omitted, time: .shortened) + " and"
        } ?? ""
        return "Today's Effort and stress\(since) pick up again when the strap is back on your wrist."
    }

    private func history(_ charge: ChargeEstimate?) -> some View {
        HStack {
            stat("Last charge", charge?.lastChargeEndedAt.map {
                Date(timeIntervalSince1970: TimeInterval($0)).formatted(.relative(presentation: .named))
            } ?? "–")
            Spacer()
            stat("Typical top-up", charge?.typicalTopUpMin.map(Self.duration) ?? "–", trailing: true)
        }
        .padding(16)
        .glass(cornerRadius: 20)
    }

    private func stat(_ label: String, _ value: String, trailing: Bool = false) -> some View {
        VStack(alignment: trailing ? .trailing : .leading, spacing: 3) {
            Text(label).font(.caption2.weight(.bold)).textCase(.uppercase).tracking(0.8).foregroundStyle(TetherBrand.sub)
            Text(value).font(.headline).monospacedDigit()
        }
    }

    static func duration(_ minutes: Double) -> String {
        let total = Int(minutes.rounded())
        return total < 60 ? "\(total) m" : "\(total / 60) h \(total % 60) m"
    }
}

/// The strap's pod as a glass capsule with liquid to the battery level. Two slow waves cross the surface
/// and bubbles rise through it at 15 frames a second; with calm motion it's a still picture.
struct ChargingPod: View {
    let percent: Int?
    let charging: Bool
    @Environment(\.calmMotion) private var calm

    private static let liquidTop = Color(red: 0.55, green: 0.9, blue: 0.72)
    private static let liquidBottom = Color(red: 0.22, green: 0.6, blue: 0.47)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15, paused: calm || !charging)) { timeline in
            let time = calm ? 0 : timeline.date.timeIntervalSinceReferenceDate
            GeometryReader { geo in
                let size = geo.size
                let corner = size.height * 0.36
                ZStack {
                    RoundedRectangle(cornerRadius: corner).fill(Color.white.opacity(0.06))
                    Canvas { context, canvasSize in
                        draw(&context, size: canvasSize, time: time)
                    }
                    .clipShape(.rect(cornerRadius: corner))
                    RoundedRectangle(cornerRadius: corner)
                        .strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.08)],
                                                     startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                    label
                }
            }
        }
        .animation(.smooth(duration: 1.1), value: percent)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(percent.map { "Strap battery \($0) percent\(charging ? ", charging" : "")" } ?? "Strap battery not read yet")
    }

    private var label: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            if charging {
                Image(systemName: "bolt.fill").font(.title2).foregroundStyle(.white.opacity(0.75))
                    .symbolEffect(.pulse, options: .repeating, isActive: !calm)
            }
            Text(percent.map(String.init) ?? "–")
                .font(.system(size: 64, weight: .heavy, design: .rounded))
                .contentTransition(.numericText(value: Double(percent ?? 0)))
            if percent != nil { Text("%").font(.title2.weight(.heavy)).foregroundStyle(.white.opacity(0.8)) }
        }
        .monospacedDigit()
        .foregroundStyle(.white)
        .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
    }

    private func draw(_ context: inout GraphicsContext, size: CGSize, time: Double) {
        let level = Double(percent ?? 0) / 100
        let surface = size.height * (1 - level)
        guard level > 0 else { return }
        func wave(speed: Double, amplitude: Double, length: Double, offset: Double) -> Path {
            Path { path in
                path.move(to: CGPoint(x: 0, y: size.height))
                for x in stride(from: 0.0, through: size.width, by: 3) {
                    let y = surface + amplitude * sin(x / length * 2 * .pi + time * speed + offset)
                    path.addLine(to: CGPoint(x: x, y: y))
                }
                path.addLine(to: CGPoint(x: size.width, y: size.height))
                path.closeSubpath()
            }
        }
        let fill = GraphicsContext.Shading.linearGradient(Gradient(colors: [Self.liquidTop, Self.liquidBottom]),
                                                         startPoint: CGPoint(x: 0, y: surface),
                                                         endPoint: CGPoint(x: 0, y: size.height))
        context.fill(wave(speed: -0.9, amplitude: 5, length: 190, offset: 1.4), with: .color(Self.liquidTop.opacity(0.45)))
        context.fill(wave(speed: 1.3, amplitude: 6, length: 160, offset: 0), with: fill)
        guard charging else { return }
        // Bubbles rise from the bottom and fade near the surface, each on its own clock.
        for index in 0..<6 {
            let seed = Double(index)
            let period = 3.6 + seed * 0.35
            let phase = (time / period + seed * 0.37).truncatingRemainder(dividingBy: 1)
            let x = size.width * (0.14 + 0.13 * seed + 0.02 * sin(time + seed))
            let depth = size.height - surface
            let y = size.height - phase * depth * 0.95
            let radius = (3 + seed.truncatingRemainder(dividingBy: 3) * 1.6) * (0.6 + phase * 0.5)
            let alpha = min(phase * 6, 1) * (1 - phase)
            context.fill(Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                         with: .color(Color.white.opacity(0.7 * alpha)))
        }
    }
}
