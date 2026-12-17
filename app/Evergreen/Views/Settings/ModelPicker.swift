import SwiftUI

/// Every model the chosen service offers, with a search; a name that isn't
/// listed can be typed in the search and used as it is.
struct ModelPicker: View {
    let connection: AIConnection
    /// A key typed but not saved yet, so a new service's list can be read with it.
    let typedKey: String
    @Binding var listed: [String]
    @Binding var chosen: String

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var loading = false
    /// The list was asked for and couldn't be read.
    @State private var failed = false

    var body: some View {
        NavigationStack {
            List {
                if let typed = typedModel {
                    Button("Use “\(typed)”") { pick(typed) }
                        .buttonStyle(TapTargetButtonStyle())
                        .accessibilityIdentifier("model.useTyped")
                }
                // Above the models: some lists are hundreds long.
                Text(note).font(.footnote).foregroundStyle(Theme.textMuted)
                    .listRowBackground(Theme.surface)
                if failed {
                    Button("Try again") { Task { await load() } }
                        .buttonStyle(TapTargetButtonStyle())
                        .listRowBackground(Theme.surface)
                }
                ForEach(choices, id: \.self) { id in choice(id) }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search or type a model")
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .navigationTitle("\(connection.name) models")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton { dismiss() } } }
            .task { await load() }
        }
    }

    private var choices: [String] {
        // The good first picks come first, then the rest as the service lists them.
        let suggested = connection.service.suggestedModels
        let all = listed.isEmpty ? suggested : suggested.filter(listed.contains) + listed.filter { !suggested.contains($0) }
        return AppModel.modelChoices(all, keeping: chosen, matching: search)
    }

    /// What was typed, when it is a model's name that isn't in the list.
    private var typedModel: String? {
        var typed = connection
        typed.model = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.modelIsValid && !choices.contains(typed.model) ? typed.model : nil
    }

    private var note: String {
        if loading { return String(localized: "Reading the list…") }
        if !listed.isEmpty {
            return [String(localized: "\(listed.count) models."), connection.service.modelListNote].compactMap(\.self).joined(separator: " ")
        }
        if needsKey { return String(localized: "The full list shows once your key is in. You can also type a model’s name above.") }
        return String(localized: "I couldn’t read \(connection.name)’s list. You can type a model’s name above.")
    }

    private var needsKey: Bool {
        !connection.service.listsModelsWithoutKey && typedKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && model.keyTail(for: connection) == nil
    }

    private func choice(_ id: String) -> some View {
        Button {
            pick(id)
        } label: {
            HStack {
                Text(id).foregroundStyle(Theme.text)
                Spacer(minLength: Theme.md)
                if id == chosen { Image(systemName: "checkmark").foregroundStyle(Theme.accent).accessibilityHidden(true) }
            }
            .frame(minHeight: TapTargetButtonStyle.minSide)
            .contentShape(Rectangle())
        }
        .listRowBackground(Theme.surface)
        .accessibilityAddTraits(id == chosen ? .isSelected : [])
    }

    private func pick(_ id: String) {
        chosen = id
        dismiss()
    }

    private func load() async {
        guard listed.isEmpty, !needsKey else { return }
        loading = true
        failed = false
        let found = await model.models(for: connection, typedKey: typedKey)
        // The sheet was closed meanwhile: another service may be shown by now.
        guard !Task.isCancelled else { return }
        loading = false
        failed = found?.isEmpty ?? true
        listed = found ?? []
    }
}
