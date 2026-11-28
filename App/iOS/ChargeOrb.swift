import SwiftUI
import TetherCore

/// Today's hero: Charge in a glass orb. The ring draws to the value, your normal sits as a faint arc on
/// the track, and the number rolls in from a dash. Before Charge exists the ring counts learning nights.
struct ChargeOrb: View {
    let charge: Double?
    let band: NormalBand?
    let progress: BaselineProgress
    /// 216 on its own; Today draws it smaller beside the Sleep and Effort cards.
    var size: CGFloat = ChargeOrb.fullSize

    @State private var shown = false

    static let fullSize: CGFloat = 216
    private var line: CGFloat { size * 0.046 }
    private var inset: CGFloat { size * 0.074 }
    private var compact: Bool { size < Self.fullSize }

    private var zone: ChargeZone? { charge.map(ChargeZone.init(charge:)) }
    private var tint: Color { zone.map(TetherBrand.charge) ?? TetherBrand.dusk }
    private var learned: Int { min(progress.scoredNights, BaselineProgress.chargeNights) }

    /// How far round the ring goes: the Charge value, or the share of learning nights done.
    private var fraction: Double {
        if let charge { return min(max(charge / 100, 0), 1) }
        if progress.isChargeReady { return 0 }
        return Double(learned) / Double(BaselineProgress.chargeNights)
    }

    var body: some View {
        ZStack {
            bead
            ring
            centre
        }
        .frame(width: size, height: size)
        // The glow spills past the orb without taking any layout space.
        .background { glow.allowsHitTesting(false) }
        .frame(maxWidth: .infinity)
        .entrance($shown, Motion.draw, delay: 0.1)
        .haptic(.impact(flexibility: .soft, intensity: 0.6), trigger: shown && charge != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var glow: some View {
        Circle()
            .fill(RadialGradient(colors: [tint.opacity(0.32), tint.opacity(0.08), .clear],
                                 center: .center, startRadius: size * 0.2, endRadius: size * 0.7))
            .frame(width: size * 1.4, height: size * 1.4)
            .opacity(shown ? 1 : 0)
    }

    private var bead: some View {
        Circle()
            .fill(LinearGradient(colors: [Color.white.opacity(0.11), Color.white.opacity(0.02)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(Circle().strokeBorder(
                LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.04)],
                               startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .overlay(alignment: .top) {
                // A soft highlight on the upper edge, as on a glass bead.
                Ellipse().fill(Color.white.opacity(0.07))
                    .frame(width: size * 0.62, height: size * 0.22)
                    .blur(radius: 10)
                    .offset(y: size * 0.07)
            }
    }

    private var ring: some View {
        let stroke = StrokeStyle(lineWidth: line, lineCap: .round)
        return ZStack {
            Circle().inset(by: inset).stroke(TetherBrand.track, lineWidth: line)
            if let band, charge != nil {
                Circle().inset(by: inset)
                    .trim(from: min(max(band.low / 100, 0), 1), to: min(max(band.high / 100, 0), 1))
                    .stroke(Color.white.opacity(0.22), style: stroke)
            }
            Circle().inset(by: inset)
                .trim(from: 0, to: shown ? fraction : 0)
                .stroke(tint, style: stroke)
                .shadow(color: tint.opacity(0.55), radius: 8)
        }
        .rotationEffect(.degrees(-90))
    }

    @ViewBuilder private var centre: some View {
        if let charge, let zone {
            let rounded = Int(charge.rounded())
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 1) {
                    Text(shown ? "\(rounded)" : "–")
                        .font(.system(size: size * 0.3, weight: .semibold, design: .rounded))
                        .contentTransition(.numericText(value: shown ? Double(rounded) : 0))
                    Text("%").font(.system(size: size * 0.12, weight: .semibold, design: .rounded))
                        .foregroundStyle(TetherBrand.sub)
                }
                .monospacedDigit()
                Text("Charge · \(zone.name)")
                    .font((compact ? Font.caption2 : .caption).weight(.semibold)).textCase(.uppercase).tracking(compact ? 0.8 : 1.2)
                    .foregroundStyle(tint)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        } else if progress.isChargeReady {
            VStack(spacing: 4) {
                Text("–").font(.system(size: size * 0.3, weight: .semibold, design: .rounded))
                    .foregroundStyle(TetherBrand.sub)
                Text("No sleep found").font(.footnote).foregroundStyle(TetherBrand.sub)
                Text("Charge").font(.caption.weight(.semibold)).textCase(.uppercase).tracking(1.2)
                    .foregroundStyle(TetherBrand.dusk)
            }
        } else {
            VStack(spacing: 4) {
                Text("Learning").font(.title2.weight(.semibold))
                Text("\(learned) of \(BaselineProgress.chargeNights) nights")
                    .font(.footnote).foregroundStyle(TetherBrand.sub).monospacedDigit()
                Text("Charge").font(.caption.weight(.semibold)).textCase(.uppercase).tracking(1.2)
                    .foregroundStyle(TetherBrand.dusk)
            }
        }
    }

    private var accessibility: String {
        guard let charge, let zone else {
            if progress.isChargeReady { return "No Charge today: no sleep found last night" }
            return "Charge is learning, \(learned) of \(BaselineProgress.chargeNights) nights"
        }
        return "Charge \(Int(charge.rounded())) percent, \(zone.name)"
    }
}

/// Text that streams in glyph by glyph the first time it appears.
struct StreamedText: View {
    let text: String
    @State private var shown = false

    var body: some View {
        Text(text)
            .textRenderer(WordStream(progress: shown ? 1 : 0))
            .entrance($shown, Motion.stream, delay: 0.45)
    }
}
