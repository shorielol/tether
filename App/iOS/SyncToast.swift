import SwiftUI
import TetherCore

/// "Synced · 4,812 readings", dropping in at the top of Today for a few seconds when a sync brings new
/// readings, or after a pull to sync. The pill and the bead above it melt together (the goo technique:
/// blur, then a hard alpha threshold), so it reads as one soft shape.
struct SyncToast: View {
    @Environment(AppModel.self) private var model
    @Environment(\.calmMotion) private var calm
    @State private var message: String?

    private static let showSeconds = 3.0
    /// `-tether.debugToast YES` shows it on launch and holds it, for screenshots.
    private static var debugToast: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "tether.debugToast")
        #else
        false
        #endif
    }

    var body: some View {
        ZStack {
            if let message {
                HStack(spacing: 8) {
                    Circle().fill(TetherBrand.good).frame(width: 8, height: 8)
                    Text(message).font(.subheadline.weight(.semibold)).monospacedDigit()
                }
                .padding(.horizontal, 16)
                .frame(height: 36)
                .background { GooeyPill() }
                .transition(calm ? .opacity : .move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(calm ? Motion.fade : .spring(duration: 0.55, bounce: 0.35), value: message)
        .onChange(of: model.collector.lastHistorySync) { _, _ in
            guard let rows = model.collector.syncLog.last?.rows, rows > 0 else { return }
            message = "Synced · \(rows.formatted()) readings"
        }
        .onChange(of: model.syncsFinished) { _, _ in
            let rows = model.collector.syncLog.last?.rows ?? 0
            message = rows > 0 ? "Synced · \(rows.formatted()) readings" : "Up to date"
        }
        .task(id: message) {
            guard message != nil else { return }
            try? await Task.sleep(for: .seconds(Self.debugToast ? 60 : Self.showSeconds))
            message = nil
        }
        .onAppear { if Self.debugToast { message = "Synced · 4,812 readings" } }
        .allowsHitTesting(false)
    }
}

/// A navy pill with a bead melted into its top edge.
private struct GooeyPill: View {
    var body: some View {
        Canvas { context, size in
            context.addFilter(.alphaThreshold(min: 0.5, color: TetherBrand.navy))
            context.addFilter(.blur(radius: 4))
            context.drawLayer { layer in
                layer.fill(Capsule().path(in: CGRect(x: 4, y: 12, width: size.width - 8, height: size.height - 16)),
                           with: .color(.black))
                layer.fill(Circle().path(in: CGRect(x: size.width / 2 - 9, y: 2, width: 18, height: 18)), with: .color(.black))
            }
        }
        .padding(.top, -10)
        .padding(.horizontal, -4)
        .padding(.bottom, -4)
    }
}
