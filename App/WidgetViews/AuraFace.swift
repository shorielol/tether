import SwiftUI
import TetherSnapshot
import WidgetKit

/// Aura: today as generative art from your own heart rate, stress and Charge. The large size adds the last
/// six days as tiles. Draws edge to edge, so its widget turns content margins off.
struct AuraFace: View {
    let entry: CanvasEntry
    let family: WidgetFamily

    private var recipe: AuraRecipe {
        let canvas = entry.today
        return AuraRecipe.make(day: canvas?.day ?? WakeDay.key(for: entry.date), heart: canvas?.heart ?? [],
                               stress: canvas?.stress ?? [], zoneName: entry.todayPlan?.zoneName)
    }

    private var caption: String {
        let day = entry.date.formatted(.dateTime.weekday(.abbreviated).day())
        return entry.todayPlan?.chargePercent.map { "\(day) · Charge \($0)" } ?? day
    }

    var body: some View {
        Group {
            if family == .systemLarge { large } else { small }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Aura, today drawn from your heart rate. \(caption)")
    }

    private var small: some View {
        ZStack(alignment: .bottomLeading) {
            AuraArt(recipe: recipe)
            if recipe.ribbons.isEmpty { empty }
            Text(caption).font(.system(size: 11, weight: .bold)).foregroundStyle(WidgetPalette.text.opacity(0.8))
                .padding(14)
        }
    }

    private var large: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                AuraArt(recipe: recipe)
                if recipe.ribbons.isEmpty { empty }
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "Aura · today", tint: WidgetPalette.zone(entry.todayPlan?.zoneName))
                    Text(caption).font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetPalette.text.opacity(0.75))
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [WidgetPalette.ink.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom))
            }
            HStack(spacing: 8) {
                ForEach(entry.canvas?.history ?? [], id: \.day) { sketch in tile(sketch) }
                if (entry.canvas?.history ?? []).isEmpty {
                    Text("Past days appear here as you wear the strap.").font(.footnote).foregroundStyle(WidgetPalette.sub)
                        .frame(maxWidth: .infinity, minHeight: 72)
                }
            }
            .padding(14)
        }
    }

    private func tile(_ sketch: DayCanvas.Sketch) -> some View {
        VStack(spacing: 4) {
            AuraArt(recipe: AuraRecipe.make(day: sketch.day, heart: sketch.heart, stress: [], zoneName: sketch.zoneName))
                .frame(height: 72)
                .clipShape(.rect(cornerRadius: 12))
            Text("\(Self.weekday(sketch.day)) · \(sketch.chargePercent.map(String.init) ?? "–")")
                .font(.system(size: 10, weight: .semibold)).monospacedDigit()
                .foregroundStyle(WidgetPalette.text.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
    }

    private var empty: some View {
        Text("Aura draws itself as your strap records today.")
            .font(.system(size: 12, weight: .medium)).foregroundStyle(WidgetPalette.sub)
            .multilineTextAlignment(.center).padding(18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    static func weekday(_ day: String) -> String {
        let parser = DateFormatter()
        parser.calendar = Calendar(identifier: .gregorian)
        parser.dateFormat = "yyyy-MM-dd"
        return parser.date(from: day)?.formatted(.dateTime.weekday(.abbreviated)) ?? "–"
    }
}

/// One Aura picture: a zone-tinted backdrop, a calm core, the ribbons and the grain.
struct AuraArt: View {
    let recipe: AuraRecipe

    static let colours = [WidgetPalette.zone("Green"), WidgetPalette.dusk, Color(red: 242 / 255, green: 184 / 255, blue: 75 / 255),
                          WidgetPalette.ember, WidgetPalette.duskLight]

    var body: some View {
        Canvas { context, size in
            let tint = recipe.zoneName.map(WidgetPalette.zone) ?? WidgetPalette.dusk
            let full = CGRect(origin: .zero, size: size)
            context.fill(Path(full), with: .radialGradient(
                Gradient(colors: [Color(red: 0.17, green: 0.2, blue: 0.44), WidgetPalette.ink]),
                center: CGPoint(x: size.width / 2, y: size.height * 0.6), startRadius: 0, endRadius: max(size.width, size.height) * 0.7))
            context.fill(Path(full), with: .radialGradient(Gradient(colors: [tint.opacity(0.28), .clear]),
                                                           center: CGPoint(x: size.width * 0.15, y: 0), startRadius: 0,
                                                           endRadius: size.height * 0.9))
            var soft = context
            soft.addFilter(.blur(radius: size.height * 0.012))
            let core = size.height * 0.2
            soft.fill(Path(ellipseIn: CGRect(x: size.width / 2 - core, y: size.height * 0.72 - core, width: core * 2, height: core * 2)),
                      with: .color(WidgetPalette.dusk.opacity(0.16)))
            for ribbon in recipe.ribbons {
                soft.stroke(Self.curve(ribbon.points, in: size),
                            with: .color(Self.colours[ribbon.colour % Self.colours.count].opacity(ribbon.opacity)),
                            style: StrokeStyle(lineWidth: max(1, ribbon.width * size.height), lineCap: .round, lineJoin: .round))
            }
            for speck in recipe.grain {
                let r = speck.size * size.height
                context.fill(Path(ellipseIn: CGRect(x: speck.x * size.width - r, y: speck.y * size.height - r, width: r * 2, height: r * 2)),
                             with: .color(.white.opacity(0.28)))
            }
        }
    }

    /// A smooth line through the points: each segment eases out of one and into the next.
    static func curve(_ points: [AuraRecipe.Point], in size: CGSize) -> Path {
        Path { path in
            let scaled = points.map { CGPoint(x: $0.x * size.width, y: $0.y * size.height) }
            guard let first = scaled.first else { return }
            path.move(to: first)
            for (from, to) in zip(scaled, scaled.dropFirst()) {
                let mid = (from.x + to.x) / 2
                path.addCurve(to: to, control1: CGPoint(x: mid, y: from.y), control2: CGPoint(x: mid, y: to.y))
            }
        }
    }
}
