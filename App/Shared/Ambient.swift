import SwiftUI

/// What every screen sits on: black, with one soft warm-white light at the top, the look of the live
/// run screen. Fixed behind the content, so it stays put as you scroll. Static on purpose: no drift
/// and nothing tied to Charge (that was the Aurora, retired December 2026).
struct Backdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            TetherBrand.ink
            Circle()
                .fill(TetherBrand.bone.opacity(TetherBrand.glowStrength))
                .frame(width: Self.size, height: Self.size)
                .blur(radius: Self.blur)
                .offset(y: Self.lift)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The run screen's light, 420 pt across and blurred 80, centred just below the top edge so the
    /// header sits in it and it has faded by the first cards.
    static let size: CGFloat = 420
    static let blur: CGFloat = 80
    static let lift: CGFloat = 40 - Backdrop.size / 2
}
