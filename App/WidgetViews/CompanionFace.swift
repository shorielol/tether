import SwiftUI
import TetherSnapshot
import WidgetKit

/// The Tether companion: the two linked rings as a little face whose mood follows your day, with one line.
struct CompanionFace: View {
    let entry: CanvasEntry

    var body: some View {
        let plan = entry.todayPlan ?? entry.plan
        let mood = CompanionMood.at(entry.now, plan: plan, canvas: entry.today)
        let line = mood.line(now: entry.now, plan: plan, canvas: entry.today, clock: WidgetClock.time)
        VStack(alignment: .leading, spacing: 6) {
            CompanionCharacter(expression: .for(mood))
                .frame(width: 120, height: 74)
                .frame(maxWidth: .infinity)
            Text(line).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(WidgetPalette.text)
                .lineLimit(3).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tether is \(Expression.for(mood).name). \(line)")
    }
}

/// How the face looks for a mood. Changes between timeline entries ease from one to the next.
struct Expression: Equatable {
    let name: String
    /// Eye height and how far down the eyes sit, in points on the 120 × 74 face.
    let eyeHeight: CGFloat
    let eyeDrop: CGFloat
    /// Sideways glance, in points.
    let glance: CGFloat
    /// -1 a frown, 0 flat, 1 a full smile.
    let smile: CGFloat
    let tilt: Double
    let bob: CGFloat
    let sleeping: Bool
    let glow: Color

    static func `for`(_ mood: CompanionMood) -> Expression {
        let green = WidgetPalette.zone("Green"), amber = Color(red: 242 / 255, green: 184 / 255, blue: 75 / 255)
        switch mood {
        case .asleep: return .init(name: "asleep", eyeHeight: 1.6, eyeDrop: 4, glance: 0, smile: 0.1, tilt: 10, bob: 4, sleeping: true, glow: DialFace.sleepColour)
        case .sleepy: return .init(name: "sleepy", eyeHeight: 3, eyeDrop: 3, glance: 0, smile: 0.2, tilt: 6, bob: 3, sleeping: true, glow: WidgetPalette.dusk)
        case .outOfTouch: return .init(name: "looking for your strap", eyeHeight: 8, eyeDrop: 0, glance: 4, smile: -0.3, tilt: -3, bob: 0, sleeping: false, glow: WidgetPalette.sub)
        case .tense: return .init(name: "tense", eyeHeight: 11, eyeDrop: -1, glance: 0, smile: -0.5, tilt: -2, bob: -1, sleeping: false, glow: WidgetPalette.zone("Red"))
        case .pushing: return .init(name: "pushing", eyeHeight: 6, eyeDrop: 1, glance: 0, smile: 1, tilt: -4, bob: -2, sleeping: false, glow: WidgetPalette.ember)
        case .inTheZone: return .init(name: "in the zone", eyeHeight: 9, eyeDrop: 0, glance: 0, smile: 0.8, tilt: 0, bob: -1, sleeping: false, glow: green)
        case .bright: return .init(name: "bright", eyeHeight: 10, eyeDrop: -1, glance: 0, smile: 1, tilt: 0, bob: -2, sleeping: false, glow: green)
        case .learning: return .init(name: "learning", eyeHeight: 9, eyeDrop: -2, glance: -2, smile: 0.25, tilt: 3, bob: 0, sleeping: false, glow: WidgetPalette.dusk)
        case .steady: return .init(name: "steady", eyeHeight: 9, eyeDrop: 0, glance: 0, smile: 0.4, tilt: -4, bob: 0, sleeping: false, glow: amber)
        }
    }
}

struct CompanionCharacter: View {
    let expression: Expression

    var body: some View {
        ZStack {
            Circle().fill(expression.glow.opacity(0.45)).frame(width: 120, height: 120).blur(radius: 30)
            ZStack {
                ring(WidgetPalette.ember, x: -16)
                ring(WidgetPalette.dusk, x: 16)
                HStack(spacing: 12) {
                    eye
                    eye
                }
                .offset(x: expression.glance, y: -4 + expression.eyeDrop)
                Mouth(smile: expression.smile)
                    .stroke(WidgetPalette.text, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 18, height: 10)
                    .offset(y: 12)
                if expression.sleeping {
                    Text("z z").font(.system(size: 11, weight: .heavy)).foregroundStyle(WidgetPalette.duskLight)
                        .offset(x: 46, y: -30)
                }
            }
            .rotationEffect(.degrees(expression.tilt))
            .offset(y: expression.bob)
        }
        .animation(.smooth(duration: 0.6), value: expression)
    }

    private var eye: some View {
        Capsule().fill(WidgetPalette.text).frame(width: 8, height: max(expression.eyeHeight, 1.6))
    }

    private func ring(_ colour: Color, x: CGFloat) -> some View {
        Circle().fill(colour.opacity(0.12))
            .overlay(Circle().strokeBorder(colour, lineWidth: 7))
            .frame(width: 60, height: 60)
            .offset(x: x)
    }
}

/// A mouth from a frown to a smile.
struct Mouth: Shape {
    var smile: CGFloat
    var animatableData: CGFloat {
        get { smile }
        set { smile = newValue }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            let mid = rect.midY
            path.move(to: CGPoint(x: rect.minX, y: mid))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: mid),
                              control: CGPoint(x: rect.midX, y: mid + smile * rect.height))
        }
    }
}
