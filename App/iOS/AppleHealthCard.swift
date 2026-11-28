import SwiftUI
import TetherCore

/// The Strap sheet's Apple Health switches: one to turn it on, then one per kind of data.
struct AppleHealthCard: View {
    @Environment(AppModel.self) private var model
    @Bindable var health: HealthSync
    @State private var asking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: Binding(get: { health.isOn }, set: { turn($0) })) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("Apple Health", systemImage: "heart.text.square").font(.subheadline.weight(.semibold))
                    Text(status).font(.caption).foregroundStyle(health.lastError == nil ? TetherBrand.sub : TetherBrand.headsUp)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(asking)
            if health.isOn {
                Divider().overlay(TetherBrand.cardStroke)
                ForEach(HealthSync.Setting.allCases) { setting in
                    Toggle(setting.title, isOn: Binding(get: { health.settings.contains(setting) },
                                                        set: { health.set(setting, $0); sync() }))
                        .font(.subheadline)
                }
                Text("Blood oxygen and skin temperature stay in Tether: the strap's readings of those aren't firm enough for Health.")
                    .font(.caption).foregroundStyle(TetherBrand.sub)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(TetherBrand.ember)
        .card()
        .animation(Motion.quick, value: health.isOn)
    }

    private var status: String {
        if let error = health.lastError { return error }
        guard health.isOn else { return "Save sleep, heart rate and workouts to Health, and show iPhone steps here." }
        guard let wrote = health.lastWrote else { return "On. Saves every ten minutes while Tether runs." }
        return "Last saved \(wrote.formatted(.relative(presentation: .named)))."
    }

    private func turn(_ on: Bool) {
        guard on else { health.isOn = false; return }
        asking = true
        Task {
            if await health.requestAccess() {
                health.isOn = true
                await model.syncHealth(force: true)
            }
            asking = false
        }
    }

    private func sync() {
        Task { await model.syncHealth(force: true) }
    }
}
