import CoreLocation
import SwiftUI

/// Settings, from the gear on Today: your memory, the AI service, what
/// Evergreen uses and what leaves the phone for each, what it does by
/// itself, and forgetting everything. Each section is a
/// small muted title over a ruled block.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var showMemory = false
    @State private var showRules = false
    @State private var confirmForget = false
    /// The AI service shown in its section.
    @State private var aiService = AIService.gemini

    var body: some View {
        NavigationStack {
            page
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { SheetDoneButton { dismiss() }.accessibilityIdentifier("settings.done") } }
                .sheet(isPresented: $showMemory) { MemoryView() }
                .sheet(isPresented: $showRules) { MyRulesView() }
                .confirmationDialog("Forget everything?", isPresented: $confirmForget, titleVisibility: .visible) {
                    Button("Forget everything", role: .destructive) { Task { await model.forget(.everything) } }
                    Button("Keep", role: .cancel) {}
                } message: {
                    Text(MemoryForgetControls.consequence(of: .everything))
                }
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.lg) {
                if let problem = model.storeProblem { WarningLine(words: problem) }
                if let problem = model.calendarProblem { WarningLine(words: problem) }
                SettingsSection("My rules") { rulesBlock }
                SettingsSection("Your memory") { memoryBlock }
                SettingsSection("AI service") { AIServiceBlock(service: $aiService) }
                SettingsSection("What I use") { SourcesBlock() }
                SettingsSection("Automatic") { ForEach(Automatic.allCases) { AutomaticToggle(what: $0) } }
                SettingsSection("Your data") { dataBlock }
                Text("Version \(AppVersion.label)")
                    .font(.footnote)
                    .foregroundStyle(Theme.textMuted)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("settings.version")
            }
            .padding(.horizontal, Theme.md)
            .padding(.vertical, Theme.lg)
        }
        .background(Theme.surface)
    }

    // MARK: Blocks

    @ViewBuilder private var rulesBlock: some View {
        Button {
            showRules = true
        } label: {
            RulesSummary(rules: model.userRules)
        }
        .accessibilityIdentifier("settings.myRules")
        RuleLine()
    }

    @ViewBuilder private var memoryBlock: some View {
        let waiting = model.reviewRows.count
        Button {
            showMemory = true
        } label: {
            OpenRow(title: "What I remember", value: waiting == 0 ? "" : String(localized: "\(waiting) to review"), valueColor: Theme.accent)
        }
        .accessibilityIdentifier("settings.memory")
        RuleLine()
    }

    @ViewBuilder private var dataBlock: some View {
        Button("Forget everything", role: .destructive) { confirmForget = true }
            .buttonStyle(TapTargetButtonStyle())
            .accessibilityIdentifier("settings.forget")
        RuleLine()
    }
}

/// One section of Settings: a small muted title over a ruled block.
private struct SettingsSection<Content: View>: View {
    let title: LocalizedStringKey
    let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Theme.sm)
            RuleLine()
            content
        }
    }
}

/// A row that opens a screen: its name, what it holds, and a chevron.
private struct OpenRow: View {
    let title: LocalizedStringKey
    let value: String
    let valueColor: Color

    var body: some View {
        HStack {
            Text(title)
                .multilineTextAlignment(.leading).foregroundStyle(Theme.text)
            Spacer()
            Text(value).foregroundStyle(valueColor)
            Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.textMuted).accessibilityHidden(true)
        }
        .font(.body)
        .frame(minHeight: TapTargetButtonStyle.minSide)
    }
}

/// A name and its value: side by side, or the value under the name when the two don't fit on one line.
private struct SettingsValueLine: View {
    let title: LocalizedStringKey
    let value: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Theme.md) {
                Text(title).foregroundStyle(Theme.text)
                Spacer(minLength: 0)
                Text(value).foregroundStyle(Theme.textMuted)
            }
            .lineLimit(1)
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text(title).foregroundStyle(Theme.text)
                Text(value).foregroundStyle(Theme.textMuted)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, Theme.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.body)
    }
}

/// Settings › My rules, in short: one line per rule, or "Off".
private struct RulesSummary: View {
    let rules: UserRules

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            line("Never plan on", rules.isOn ? rules.restDaysText : String(localized: "Off"))
            if rules.isOn {
                line("Days I go out", String(localized: "No workout"))
                line("Days I’m home all day", String(localized: "Always plan one"))
                line("Session length", rules.lengthText)
                line("Plan between", rules.windowText)
                line("Equipment", rules.equipmentText)
                line("Movements to avoid", rules.avoid.isEmpty ? String(localized: "None") : rules.avoid.count.formatted())
            }
        }
    }

    private func line(_ title: LocalizedStringKey, _ value: String) -> some View {
        SettingsValueLine(title: title, value: value)
            .frame(minHeight: Theme.summaryRowHeight)
    }
}

/// What I use: each source, whether it is allowed, and in one line what it is for. What leaves the phone for it is a tap
/// away (README › What leaves your phone).
private struct SourcesBlock: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        SourceRow(
            id: "Apple Health", title: "Apple Health", state: .from(!model.workouts.isEmpty, offWord: "Nothing read yet"),
            hint: "Your workouts, heart rate and sleep.",
            leaves: "Only a short table of facts goes to the AI, never raw readings.")
        SourceRow(
            id: "Calendar", title: "Calendar", state: .from(model.calendarAccess == .on),
            hint: "Read on this phone, for busy times and days out.",
            leaves:
                "With a home set, an event’s typed place goes to Apple’s geocoder to check whether it’s home, and each place found is kept on this phone. Event titles and places never go to the AI."
        )
        if model.google.isOffered { GoogleSourceRow() }
        SourceRow(
            id: "Location", title: "Location", state: .from(model.locationAllowed),
            hint: "For the forecast, gyms nearby and days out.",
            leaves:
                "Rounded to about a kilometre, it goes to Open-Meteo for the forecast and, when rain is due on an outdoor workout, to Apple Maps to find gyms nearby. Home and how far you are from it stay on this phone. It never goes to the AI."
        )
        SourceRow(
            id: "Notifications", title: "Notifications", state: .from(model.notificationAccess == .on),
            hint: "Made on this phone. Nothing leaves it.")
    }
}

/// Google Calendar: whose it is and a way out, or a way in.
private struct GoogleSourceRow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    title
                    Spacer()
                    action
                }
                VStack(alignment: .leading, spacing: 0) {
                    title
                    action
                }
            }
            .frame(minHeight: TapTargetButtonStyle.minSide)
            hint
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
            // Also while connected: reading it can fail later.
            GoogleProblem()
            RuleLine().padding(.top, Theme.sm)
        }
    }

    private var title: some View { Text("Google Calendar").font(.body).foregroundStyle(Theme.text) }

    @ViewBuilder private var action: some View {
        // Also once Google ended it: what was read last is still here until it is let go.
        if model.google.standing == .ended { GoogleConnectButton("Connect again").buttonStyle(TapTargetButtonStyle(weight: .semibold)) }
        if model.google.isConnected {
            Button("Disconnect") { Task { await model.disconnectGoogle() } }
                .buttonStyle(TapTargetButtonStyle())
                .accessibilityLabel("Disconnect Google Calendar")
                .accessibilityIdentifier("settings.google.disconnect")
        } else {
            GoogleConnectButton("Connect").buttonStyle(TapTargetButtonStyle(weight: .semibold))
        }
    }

    private var hint: Text {
        if model.google.isConnected, let account = model.google.account {
            return Text("\(account). Read only: when and where your events are, never their titles.")
        }
        return Text("Read only: when and where your events are, never their titles.")
    }
}

/// One source: its state, a way to iOS Settings when it is off, and what leaves the phone for it.
private struct SourceRow: View {
    enum Standing {
        case allowed
        /// Off, in these words ("Off", "Nothing read yet").
        case off(LocalizedStringKey)

        static func from(_ on: Bool, offWord: LocalizedStringKey = "Off") -> Standing { on ? .allowed : .off(offWord) }
    }

    /// For UI tests, the same in every language.
    let id: String
    let title: LocalizedStringKey
    let state: Standing
    let hint: LocalizedStringKey
    /// What leaves the phone for it, when anything does.
    var leaves: LocalizedStringKey?

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            HStack {
                Text(title).font(.body).foregroundStyle(Theme.text)
                Spacer()
                stateView
            }
            .frame(minHeight: TapTargetButtonStyle.minSide)
            Text(hint)
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, leaves == nil ? Theme.sm : 0)
            if let leaves { MoreDetail("What leaves this phone", words: Text(leaves)) }
            RuleLine()
        }
    }

    @ViewBuilder private var stateView: some View {
        switch state {
        case .allowed:
            Text("Allowed").font(.footnote.weight(.semibold)).foregroundStyle(Theme.success)
        case .off(let word):
            Text(word).font(.footnote).foregroundStyle(Theme.textMuted)
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(TapTargetButtonStyle(font: .footnote, weight: .semibold))
            .accessibilityLabel(Text("Open iOS Settings for \(Text(title))"))
            .accessibilityIdentifier("settings.openSettings.\(id)")
        }
    }
}
