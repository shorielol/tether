import Charts
import SwiftUI

extension View {
    /// Press and hold a chart, then drag, to read the value under your finger. A quick tap still reaches
    /// whatever the chart sits in (a card that opens a detail screen), and scrolling is untouched.
    /// Letting go clears the reading. Each new point gives a light tick.
    func scrubbable<Value: Plottable & Equatable>(_ selection: Binding<Value?>) -> some View {
        modifier(ChartScrub(selection: selection))
    }
}

private struct ChartScrub<Value: Plottable & Equatable>: ViewModifier {
    @Binding var selection: Value?

    func body(content: Content) -> some View {
        content
            .chartXSelection(value: $selection)
            .chartGesture { proxy in
                LongPressGesture(minimumDuration: 0.25)
                    .sequenced(before: DragGesture(minimumDistance: 0))
                    .onChanged { value in
                        if case .second(true, let drag?) = value { proxy.selectXValue(at: drag.location.x) }
                    }
                    .onEnded { _ in selection = nil }
            }
            .haptic(.selection, trigger: selection)
    }
}
