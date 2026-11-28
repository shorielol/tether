import SwiftUI

/// Colours and the Aurora backdrop the widgets share. Compiled into the widget extension and, for the
/// debug widget gallery, the app. Widgets can't use `App/Shared`, so the tokens they need live here.
enum WidgetPalette {
    static let ink = Color(red: 10 / 255, green: 12 / 255, blue: 16 / 255)
    static let text = Color(red: 242 / 255, green: 244 / 255, blue: 247 / 255)
    static let sub = Color(red: 163 / 255, green: 169 / 255, blue: 181 / 255)
    static let ember = Color(red: 1, green: 138 / 255, blue: 76 / 255)
    static let dusk = Color(red: 140 / 255, green: 155 / 255, blue: 1)
    static let duskLight = Color(red: 183 / 255, green: 192 / 255, blue: 1)
    static let track = Color.white.opacity(0.12)

    /// Charge zone by name, as the app colours it.
    static func zone(_ name: String?) -> Color {
        switch name {
        case "Green": Color(red: 127 / 255, green: 214 / 255, blue: 168 / 255)
        case "Yellow": Color(red: 242 / 255, green: 184 / 255, blue: 75 / 255)
        case "Red": Color(red: 1, green: 112 / 255, blue: 136 / 255)
        default: dusk
        }
    }

    static func zoneName(_ charge: Int?) -> String? {
        guard let charge else { return nil }
        return charge >= 67 ? "Green" : charge >= 34 ? "Yellow" : "Red"
    }
}

/// Ink with two soft glows: the main tint top left, a second colour bottom right. Static, so it costs
/// nothing to draw again.
struct AuroraWidgetBackground: View {
    let tint: Color
    var second: Color = WidgetPalette.dusk

    var body: some View {
        GeometryReader { geo in
            ZStack {
                WidgetPalette.ink
                Circle().fill(tint.opacity(0.5))
                    .frame(width: geo.size.height * 1.1, height: geo.size.height * 1.1)
                    .blur(radius: geo.size.height * 0.22)
                    .position(x: geo.size.height * 0.15, y: geo.size.height * 0.05)
                Circle().fill(second.opacity(0.35))
                    .frame(width: geo.size.height * 0.95, height: geo.size.height * 0.95)
                    .blur(radius: geo.size.height * 0.22)
                    .position(x: geo.size.width - geo.size.height * 0.05, y: geo.size.height * 1.05)
            }
        }
    }
}

/// A small uppercase label, the widgets' eyebrow.
struct Eyebrow: View {
    let text: String
    var tint: Color = WidgetPalette.sub

    var body: some View {
        Text(text).font(.system(size: 11, weight: .heavy)).tracking(1).textCase(.uppercase)
            .foregroundStyle(tint).lineLimit(1).minimumScaleFactor(0.7)
    }
}
