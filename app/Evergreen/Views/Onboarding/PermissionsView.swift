import SwiftUI

/// Onboarding screen 2: the three permissions on one page, each with its own
/// Allow button and one plain line on what it is for, read before the system
/// asks. Every row works the same way: Allow, answer, "Allowed". A denial never
/// blocks the app. What each row asks and how it stands lives in the model
/// (AppModel+ViewLogic.swift).
struct PermissionsView: View {
    let onContinue: () -> Void

    @Environment(AppModel.self) private var model
    /// The rows tapped on this page, for the answers the system doesn't report (Apple Health) or not at once.
    @State private var asked: Set<SetupPermission> = []
    @State private var busy = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    ForEach(SetupPermission.allCases, id: \.self) { permission in
                        row(permission)
                        // Many plan in Google, which the iPhone's own calendar may not hold.
                        if permission == .calendar, model.google.isOffered { GooglePermissionRow() }
                    }
                    Text("To plan, a short summary goes to the AI you connect. Settings › What I use says what leaves this phone.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textMuted)
                        .padding(.vertical, Theme.md)
                }
                .padding(.top, Theme.xl)
            }
            Button("Continue", action: onContinue)
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, Theme.md)
                .accessibilityIdentifier("permissions.ready")
        }
        .disabled(busy)
        .padding(.horizontal, Theme.md)
        .padding(.bottom, Theme.lg)
        .background(Theme.surface)
    }

    @ViewBuilder private var header: some View {
        Text("What may I use to plan your week?")
            .agentFont(Theme.pageTitleSize, relativeTo: .title)
            .foregroundStyle(Theme.text)
            .accessibilityAddTraits(.isHeader)
        Text("Say no to any of them and I plan with the rest.")
            .font(.body)
            .foregroundStyle(Theme.textMuted)
            .padding(.top, Theme.sm)
            .padding(.bottom, Theme.md)
    }

    private func row(_ permission: SetupPermission) -> some View {
        PermissionRow(permission: permission, state: model.permissionState(permission, asked: asked)) { allow(permission) }
    }

    private func allow(_ permission: SetupPermission) {
        busy = true
        Task {
            await model.askPermission(permission)
            asked.insert(permission)
            busy = false
        }
    }
}

/// One permission: icon, name, one line on why, and its Allow button.
struct PermissionRow: View {
    let permission: SetupPermission
    let state: PermissionState
    let action: () -> Void

    var body: some View {
        PermissionLine(symbol: permission.symbol, title: permission.title, detail: permission.detail) { trailing }
            .accessibilityIdentifier("permissions.row.\(permission.rawValue)")
    }

    @ViewBuilder
    private var trailing: some View {
        switch state {
        case .ask:
            Button("Allow", action: action)
                .buttonStyle(GhostButtonStyle())
                .fixedSize()
                .accessibilityLabel("Allow \(permission.title)")
                .accessibilityIdentifier("permissions.allow.\(permission.rawValue)")
        case .on, .asked:
            allowed
        case .off:
            Text("Off")
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .frame(minHeight: TapTargetButtonStyle.minSide)
                .accessibilityIdentifier("permissions.off.\(permission.rawValue)")
        }
    }

    /// Health never says whether it was granted, so an answered prompt reads the same as every other row.
    private var allowed: some View {
        Label("Allowed", systemImage: "checkmark")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.success)
            .frame(minHeight: TapTargetButtonStyle.minSide)
            .accessibilityIdentifier("permissions.allowed.\(permission.rawValue)")
    }
}

/// Google Calendar beside the other permissions: "Connect" opens Google's own sign-in page, "Not now" leaves it for
/// Settings. What is read is said before either is tapped.
private struct GooglePermissionRow: View {
    @Environment(AppModel.self) private var model
    @State private var putOff = false

    var body: some View {
        PermissionLine(
            symbol: "calendar.badge.plus", title: String(localized: "Google Calendar"),
            detail: String(localized: "If you plan in Google. Read only: when and where, never titles.")
        ) {
            if model.google.standing == .on {
                Label("Connected", systemImage: "checkmark")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.success)
                    .frame(minHeight: TapTargetButtonStyle.minSide)
            } else if putOff {
                Text("Later, in Settings").font(.footnote).foregroundStyle(Theme.textMuted).frame(minHeight: TapTargetButtonStyle.minSide)
            } else {
                VStack(spacing: 0) {
                    GoogleConnectButton("Connect").buttonStyle(GhostButtonStyle())
                    Button("Not now") { putOff = true }
                        .buttonStyle(TapTargetButtonStyle(font: .footnote))
                        .accessibilityLabel("Not now: Google Calendar")
                        .accessibilityIdentifier("permissions.google.notNow")
                }
                .fixedSize()
            }
        }
        .accessibilityIdentifier("permissions.row.google")
        GoogleProblem()
    }
}

/// The look of every row: icon, name, one line on why, and what can be done about it.
private struct PermissionLine<Trailing: View>: View {
    let symbol: String
    let title: String
    let detail: String
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The icon's size and the column it sits in.
    private static var symbolSize: CGFloat { 24 }
    private static var symbolColumn: CGFloat { 28 }

    var body: some View {
        // At the largest text sizes the button goes under the words, or it would leave them a narrow strip.
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.sm)) : AnyLayout(HStackLayout(spacing: Theme.md))
        layout {
            Image(systemName: symbol)
                .font(.system(size: Self.symbolSize, weight: .regular))
                .foregroundStyle(Theme.text)
                .frame(width: Self.symbolColumn)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.xxs) {
                Text(title).font(.body.weight(.medium)).foregroundStyle(Theme.text)
                Text(detail).font(.footnote).foregroundStyle(Theme.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.vertical, Theme.md)
        .frame(minHeight: TapTargetButtonStyle.minSide)
        .overlay(alignment: .bottom) {
            RuleLine()
        }
        .accessibilityElement(children: .contain)
    }
}

/// How the first-setup page names each permission and says what it is for, before the system asks.
extension SetupPermission {
    fileprivate var title: String {
        switch self {
        case .calendar: String(localized: "Calendar")
        case .health: String(localized: "Apple Health")
        case .notifications: String(localized: "Notifications")
        }
    }

    fileprivate var symbol: String {
        switch self {
        case .calendar: "calendar"
        case .health: "heart"
        case .notifications: "bell"
        }
    }

    fileprivate var detail: String {
        switch self {
        case .calendar: String(localized: "To find your free time and keep clear of meetings.")
        case .health: String(localized: "Your workouts, heart rate and sleep tell me how hard to go.")
        case .notifications: String(localized: "To remind you, and to ask when a meeting lands on a workout.")
        }
    }
}
