import SwiftUI

/// What every tab sits on: true black, edge to edge. On an OLED screen that's pixels off, so cards
/// and data are the only lit things. (This replaced the Aurora mesh gradient in December 2026.)
struct Backdrop: View {
    var body: some View {
        TetherBrand.ink
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
