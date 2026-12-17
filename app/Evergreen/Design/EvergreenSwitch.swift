import SwiftUI

/// Every switch in the app, so none of them falls back on the app's own tint, which hides the white knob in dark mode.
struct EvergreenSwitch: View {
    let title: Text
    @Binding var isOn: Bool

    init(_ title: LocalizedStringKey, isOn: Binding<Bool>) {
        self.title = Text(title)
        _isOn = isOn
    }

    /// A title already in the person's language, such as a movement's or a setting's name.
    init(verbatim title: String, isOn: Binding<Bool>) {
        self.title = Text(verbatim: title)
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) { title }.tint(Theme.switchOn)
    }
}
