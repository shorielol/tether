import SwiftUI
import TetherCore

/// Pick what a workout was: your recent sports first, then every listed one, searchable. A name that
/// isn't listed can be added as your own.
struct SportPicker: View {
    @Binding var selection: Sport
    let recent: [Sport]
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var typed: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var matches: [Sport] {
        typed.isEmpty ? Sport.catalog : Sport.catalog.filter { $0.name.localizedCaseInsensitiveContains(typed) }
    }

    var body: some View {
        List {
            if !typed.isEmpty, !matches.contains(where: { $0.name.caseInsensitiveCompare(typed) == .orderedSame }) {
                Section { row(Sport.named(typed), title: "Add \u{201C}\(typed)\u{201D}") }
            }
            if typed.isEmpty, !recent.isEmpty {
                Section("Yours") { ForEach(recent) { row($0) } }
            }
            Section(typed.isEmpty ? "All" : "Listed") { ForEach(matches) { row($0) } }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: "Football, yoga, rowing…")
        .navigationTitle("Type").navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ sport: Sport, title: String? = nil) -> some View {
        Button {
            selection = sport
            dismiss()
        } label: {
            HStack {
                Label { Text(title ?? sport.name) } icon: { SportIcon(symbol: sport.symbol) }
                Spacer()
                if sport.id == selection.id {
                    Image(systemName: "checkmark").foregroundStyle(TetherBrand.ember).accessibilityLabel("Chosen")
                }
            }
        }
        .tint(TetherBrand.text)
    }
}

/// A sport's symbol, or a general one where this iOS version doesn't have it.
struct SportIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: UIImage(systemName: symbol) != nil ? symbol : "figure.mixed.cardio")
    }
}

/// The sport row in a workout's edit or add sheet, opening the picker.
struct SportRow: View {
    @Environment(AppModel.self) private var model
    @Binding var sport: Sport

    var body: some View {
        NavigationLink {
            SportPicker(selection: $sport,
                        recent: model.workoutEdits.learner.recentLabels().prefix(5).compactMap(Sport.lookup))
        } label: {
            LabeledContent("Type") {
                Label { Text(sport.name) } icon: { SportIcon(symbol: sport.symbol) }
            }
        }
    }
}
