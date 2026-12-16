import SwiftUI

/// Colours and the black background the widgets share. Compiled into the widget extension and, for the
/// debug widget gallery, the app. Widgets can't use `App/Shared`, so the tokens they need live here.
enum WidgetPalette {
    static let ink = Color.black
    static let text = Color(red: 245 / 255, green: 245 / 255, blue: 247 / 255)
    static let sub = Color(red: 152 / 255, green: 152 / 255, blue: 159 / 255)
    static let ember = Color(red: 1, green: 138 / 255, blue: 76 / 255)
    static let dusk = Color(red: 140 / 255, green: 155 / 255, blue: 1)
    static let duskLight = Color(red: 183 / 255, green: 192 / 255, blue: 1)
    static let track = Color.white.opacity(0.12)
    static let bone = Color(red: 233 / 255, green: 225 / 255, blue: 207 / 255)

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

/// Black with the app's soft warm-white light at the top. `tint` and `second` are kept so the call
/// sites read the same; colour lives in the widget's content, not its background.
struct WidgetBackground: View {
    var tint: Color = WidgetPalette.ink
    var second: Color = WidgetPalette.ink

    var body: some View {
        GeometryReader { geo in
            let size = max(geo.size.width, geo.size.height) * 1.1
            ZStack(alignment: .top) {
                WidgetPalette.ink
                Circle().fill(WidgetPalette.bone.opacity(0.26))
                    .frame(width: size, height: size)
                    .blur(radius: size * 0.19)
                    .offset(y: -size * 0.62)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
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
