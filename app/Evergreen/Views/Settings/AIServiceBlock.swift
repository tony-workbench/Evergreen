import SwiftUI

/// The AI service, in Settings and as the last onboarding step: the service,
/// its model, the key with Paste, one button that checks the connection and
/// saves, with its result below it, and "Remove key". What is picked here is
/// used only once the check has passed; until then the old connection stays.
struct AIServiceBlock: View {
    /// The service shown, shared with the page around it (where to get a key).
    @Binding var service: AIService
    @Environment(AppModel.self) private var model
    @State private var address = ""
    @State private var modelId = ""
    @State private var key = ""
    /// The models the shown service lists, once read.
    @State private var listed: [String] = []
    /// The end of the key saved for the shown service; nil when there is none.
    @State private var keyTail: String?
    @State private var choosingModel = false
    @State private var checking = false
    @State private var checkTask: Task<Void, Never>?
    /// The result of the last check, in words; and whether it failed.
    @State private var result: String?
    @State private var failed = false
    @State private var canPaste = false
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The clipboard as it was when the key was pasted: once the key is saved, the copy left there is cleared.
    @State private var pastedFrom: Int?
    @Environment(\.scenePhase) private var scenePhase

    /// The key's row, a little taller than a tap target to hold the paste button's capsule.
    private static let keyRowHeight: CGFloat = 52

    private static let words = "Evergreen talks only to the AI service you choose, with your key. What else leaves this phone, and for what, is under What I use."

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Self.words)
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Theme.sm)
            rule
            row("Service") { serviceChoice }.disabled(checking)
            rule
            if service == .custom {
                addressRow.disabled(checking)
                rule
            }
            modelRow.disabled(checking)
            rule
            keyRow.disabled(checking)
            keySafety
            rule
            checkRow
                .onChange(of: key) { old, new in
                    if !key.isEmpty && !checking { result = nil }
                    // Several characters at once are a paste, also one from the field's own menu.
                    if new.count > old.count + 1, UIPasteboard.general.hasStrings { pastedFrom = UIPasteboard.general.changeCount }
                }
                .onChange(of: [modelId, address]) { _, _ in if !checking { result = nil } }
            if keyTail?.isEmpty == false { removeRow }
            rule
        }
        .onAppear { show(model.aiConnection) }
        .onChange(of: service) { _, now in
            guard now != shown.service else { return }
            show(now == model.aiConnection.service ? model.aiConnection : .saved(now, in: model.settings))
        }
        .sheet(isPresented: $choosingModel) {
            ModelPicker(connection: chosen, typedKey: key, listed: $listed, chosen: $modelId)
        }
    }

    /// What the fields say now.
    private var chosen: AIConnection { AIConnection(service: service, customAddress: address, model: modelId) }
    @State private var shown = AIConnection.standard

    /// Fills the fields with what was last used with a service. A key typed for another service is dropped, never carried over.
    private func show(_ connection: AIConnection) {
        shown = connection
        service = connection.service
        address = connection.customAddress
        modelId = connection.model
        listed = connection == model.aiConnection ? model.aiModels : []
        key = ""
        result = nil
        keyTail = model.keyTail(for: connection)
    }

    private var serviceChoice: some View {
        Picker("Service", selection: $service) {
            ForEach(AIService.allCases) { Text($0.name).tag($0) }
        }
        .labelsHidden()
        .tint(Theme.textMuted)
        .accessibilityIdentifier("ai.service")
    }

    private var addressRow: some View {
        TextField("Address", text: $address, prompt: Theme.prompt("https://… (chat completions)"))
            .keyboardType(.URL)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.body)
            .foregroundStyle(Theme.text)
            .frame(minHeight: TapTargetButtonStyle.minSide)
            .onChange(of: address) { _, _ in
                // Another address is another place: its own saved key, its own models, and no key typed for the last one.
                guard address != shown.customAddress else { return }
                shown.customAddress = address
                key = ""
                listed = []
                keyTail = chosen.base == nil ? nil : model.keyTail(for: chosen)
            }
            .accessibilityIdentifier("ai.address")
    }

    private var modelRow: some View {
        Button { choosingModel = true } label: {
            row("Model") {
                HStack(spacing: Theme.xs) {
                    Text(modelId.isEmpty ? "Choose" : modelId)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Image(systemName: "chevron.right").font(.footnote).accessibilityHidden(true)
                }
                .foregroundStyle(Theme.textMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("ai.model")
    }

    /// The field and Paste side by side; at the largest text sizes Paste stands under it, so the field keeps the whole width.
    private var keyRow: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Theme.sm))
        return layout {
            SecureField(keyLabel, text: $key, prompt: Theme.prompt(placeholder))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit(check)
                .accessibilityLabel(keyLabel)
                // The whole row takes the tap, not only the line of text.
                .frame(minHeight: Self.keyRowHeight)
                .accessibilityIdentifier("ai.key")
            pasteButton
        }
        .onAppear(perform: lookForText)
        .onChange(of: scenePhase) { _, phase in if phase == .active { lookForText() } }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in lookForText() }
    }

    /// How the key is kept (`AIKey`).
    private var keySafety: some View {
        Label("Encrypted on this iPhone, and cleared from your clipboard once it’s saved.", systemImage: "lock.fill")
            .font(.footnote)
            .foregroundStyle(Theme.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.bottom, Theme.sm)
            .accessibilityIdentifier("ai.keySafety")
    }

    /// Takes the pasted key off the clipboard, unless something else has been copied since.
    private func clearPastedKey() {
        if let pastedFrom, pastedFrom == UIPasteboard.general.changeCount { UIPasteboard.general.items = [] }
        pastedFrom = nil
    }

    @ViewBuilder private var pasteButton: some View {
        if canPaste {
            // The system's own paste button: it reads the clipboard only when tapped.
            PasteButton(payloadType: String.self) { strings in
                key = strings.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                pastedFrom = UIPasteboard.general.changeCount
                result = nil
            }
            .labelStyle(.titleOnly)
            .buttonBorderShape(.capsule)
            .tint(Theme.accent)
        } else {
            // With no text copied the system's button fades until it can't be read in dark mode: an outline stands in.
            Button("Paste") {}
                .font(.body)
                .foregroundStyle(Theme.textMuted)
                .padding(.horizontal, Theme.md)
                .padding(.vertical, Theme.sm)
                .overlay { Capsule().strokeBorder(Theme.controlBorder, lineWidth: Theme.borderWidth) }
                .disabled(true)
                .accessibilityHint("Copy your key first")
        }
    }

    /// Whether there is text to paste. This asks only what kind of thing is copied, not what it says.
    private func lookForText() { canPaste = UIPasteboard.general.hasStrings }

    private var checkRow: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            Button(checking ? "Checking…" : "Check connection & save", action: check)
                .buttonStyle(GhostButtonStyle())
                .disabled(checking || (key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && keyTail == nil))
                .accessibilityIdentifier("ai.check")
            if let result {
                Text(result)
                    .font(.footnote)
                    .foregroundStyle(failed ? Theme.warning : Theme.success)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ai.result")
            } else if model.aiConnected, chosen != model.aiConnection {
                Text("Still using \(model.aiConnection.name) (\(model.aiConnection.model)) until you check and save.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, Theme.sm)
    }

    @ViewBuilder private var removeRow: some View {
        rule
        Button("Remove key", action: remove)
            .font(.body)
            .foregroundStyle(Theme.text)
            .frame(minHeight: TapTargetButtonStyle.minSide)
            .accessibilityHint("Takes the key off this phone")
            .accessibilityIdentifier("ai.remove")
    }

    private var keyLabel: String { service == .custom ? "API key" : "\(service.name) API key" }

    /// The field never shows a key: with one saved, it says so with the last four characters.
    private var placeholder: String {
        // The service is named two rows up; the short words also fit at the largest text sizes.
        guard let keyTail else { return "API key" }
        return keyTail.isEmpty ? "Connected for this run" : "Saved, key ending \(keyTail)"
    }

    private var rule: some View { Rectangle().fill(Theme.rule).frame(height: Theme.borderWidth) }

    private func row(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack {
            Text(title).foregroundStyle(Theme.text)
            Spacer(minLength: Theme.md)
            value()
        }
        .font(.body)
        .frame(minHeight: TapTargetButtonStyle.minSide)
    }

    private func check() {
        guard !checking else { return }
        checking = true
        result = nil
        let typed = key.trimmingCharacters(in: .whitespacesAndNewlines), wanted = chosen
        checkTask = Task {
            let problem = await model.connectAI(key: typed, to: wanted)
            guard !Task.isCancelled else { return }
            failed = problem != nil
            result = problem.map { "Connection failed: \($0)" } ?? AIServiceBlock.connected(to: wanted)
            if problem == nil {
                // The field never keeps a key that was accepted.
                key = ""
                clearPastedKey()
                keyTail = model.aiKeyTail
                listed = model.aiModels
            }
            checking = false
            if let result { AccessibilityNotification.Announcement(result).post() }
        }
    }

    /// "Connected and saved. Evergreen now uses gemini-3.8-flash from Gemini."
    static func connected(to connection: AIConnection) -> String {
        "Connected and saved. Evergreen now uses \(connection.model) from \(connection.name)."
    }

    private func remove() {
        checkTask?.cancel()
        checkTask = nil
        checking = false
        key = ""
        model.removeKey(for: chosen)
        keyTail = model.keyTail(for: chosen)
        result = nil
    }
}
