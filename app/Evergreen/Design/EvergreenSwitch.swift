import SwiftUI

/// Every switch in the app, so none of them falls back on the app's own tint, which hides the white knob in dark mode.
struct EvergreenSwitch: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        Toggle(title, isOn: $isOn).tint(Theme.switchOn)
    }
}
