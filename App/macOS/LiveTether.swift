import SwiftUI
import TetherCore

/// Tether's signature: iPhone and Mac joined by a line, with the strap's heart sitting toward
/// whichever one holds it. While this Mac records, a pulse runs from the heart to the Mac at the
/// wearer's real heart rate. With Reduce Motion on it holds still.
struct LiveTether: View {
    enum Scale { case compact, large }

    let holder: LinkHolder
    var handedOver = false
    var scale: Scale = .compact

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var glyphFont: Font { scale == .compact ? .system(size: 13, weight: .regular) : .system(size: 40, weight: .light) }
    private var heartSize: CGFloat { scale == .compact ? 11 : 34 }
    private var lineWidth: CGFloat { scale == .compact ? 1.5 : 3 }
    private var height: CGFloat { scale == .compact ? 18 : 64 }

    /// Where the heart sits along the line, 0 = iPhone end, 1 = Mac end.
    private var heartPosition: CGFloat {
        if handedOver { return 0.28 }
        switch holder {
        case .thisDevice: return 0.72
        case .otherDevice: return 0.28
        case .nobody, .bluetoothOff: return 0.5
        }
    }

    private var bpm: Int? { if case .thisDevice(let bpm) = holder { bpm } else { nil } }
    /// Only the large tether beats. In the toolbar any per-frame change made AppKit relayout the toolbar item
    /// 30 times a second (about a third of a core), and the toolbar already shows the bpm as text.
    private var beating: Bool { bpm != nil && !reduceMotion && !handedOver && scale == .large }
    private var isOnThisMac: Bool { if case .thisDevice = holder { !handedOver } else { false } }
    private var isWithPhone: Bool { holder == .otherDevice || handedOver }

    var body: some View {
        HStack(spacing: scale == .compact ? 6 : 18) {
            Image(systemName: "iphone")
                .font(glyphFont)
                .foregroundStyle(isWithPhone ? .primary : .tertiary)
            // Drawn into one Canvas layer: moving real views every frame made AppKit lay out the whole window
            // 30 times a second whenever this sat in the toolbar.
            TimelineView(.animation(minimumInterval: 1 / 15, paused: !beating)) { context in
                let phase = beatPhase(at: context.date)
                Canvas { canvas, size in draw(in: &canvas, size: size, phase: phase) } symbols: {
                    // Set once as a symbol, not re-typeset as text every frame.
                    heartSymbol.tag(Self.heartTag)
                }
            }
            .frame(height: height)
            Image(systemName: "laptopcomputer")
                .font(glyphFont)
                .foregroundStyle(isOnThisMac ? .primary : .tertiary)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.45), value: heartPosition)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, phase: Double) {
        let midY = size.height / 2
        let heartX = size.width * heartPosition
        stroke(&canvas, from: 0, to: heartX, midY: midY, live: isWithPhone)
        stroke(&canvas, from: heartX, to: size.width, midY: midY, live: isOnThisMac)
        if beating {
            let eased = 1 - pow(1 - phase, 3)
            let diameter = lineWidth * 2.6
            let x = heartX + (size.width - heartX) * eased
            canvas.fill(Path(ellipseIn: CGRect(x: x - diameter / 2, y: midY - diameter / 2, width: diameter, height: diameter)),
                        with: .color(Theme.ember.opacity(1 - phase * 0.8)))
        }
        guard let heart = canvas.resolveSymbol(id: Self.heartTag) else { return }
        let scale = 1 + 0.12 * (beating ? max(0, 1 - phase * 5) : 0)
        canvas.drawLayer { layer in
            layer.translateBy(x: heartX, y: midY)
            layer.scaleBy(x: scale, y: scale)
            layer.draw(heart, at: .zero, anchor: .center)
        }
    }

    private static let heartTag = "heart"

    private var heartSymbol: some View {
        let filled = isOnThisMac || isWithPhone
        return Image(systemName: filled ? "heart.fill" : "heart")
            .font(.system(size: heartSize, weight: .semibold))
            .foregroundStyle(filled ? AnyShapeStyle(Theme.ember) : AnyShapeStyle(.secondary))
    }

    private func stroke(_ canvas: inout GraphicsContext, from start: CGFloat, to end: CGFloat, midY: CGFloat, live: Bool) {
        var line = Path()
        line.move(to: CGPoint(x: start, y: midY))
        line.addLine(to: CGPoint(x: end, y: midY))
        canvas.stroke(line, with: .color(live ? Theme.ember : Theme.grid),
                      style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: live ? [] : [3, 4]))
    }

    /// 0 at each beat, rising to 1 just before the next.
    private func beatPhase(at date: Date) -> Double {
        guard let bpm, bpm > 0 else { return 0 }
        let period = 60 / Double(bpm)
        return date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
    }

    private var accessibilityText: String {
        if handedOver { return "Strap handed to your iPhone" }
        switch holder {
        case .thisDevice(let bpm?): return "Strap recording on this Mac, \(bpm) beats per minute"
        case .thisDevice(nil): return "Strap connected to this Mac, waiting for a beat"
        case .otherDevice: return "Strap is with your iPhone"
        case .bluetoothOff: return "Bluetooth is off on this Mac"
        case .nobody: return "Looking for your strap"
        }
    }
}
