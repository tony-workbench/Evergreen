import SwiftUI

/// One thing Evergreen does by itself, with its switch and a one-line hint.
struct AutomaticToggle: View {
    let what: Automatic

    @Environment(AppModel.self) private var model
    @State private var isOn = true

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.xxs) {
            EvergreenSwitch(verbatim: what.title, isOn: $isOn)
                .font(.body)
                .frame(minHeight: TapTargetButtonStyle.minSide)
                .accessibilityIdentifier("automatic.\(what.rawValue)")
            Text(what.hint)
                .font(.footnote)
                .foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Theme.sm)
            RuleLine()
        }
        .onAppear { isOn = what.isOn(model.settings) }
        .onChange(of: isOn) { _, on in
            guard on != what.isOn(model.settings) else { return }
            model.settings.set(on, forKey: what.rawValue)
            if what.changesReminders { Task { await model.scheduleHomeNotifications() } }
            if what == .meetings { Task { await model.tick() } }
            if what == .shoes { Task { await model.shoeCheckChanged() } }
        }
    }
}
