import SwiftUI

/// "Done" in a sheet's toolbar, which only closes the sheet and so is never disabled. Its words are drawn in the text
/// colour and semibold on purpose: left to the system, a half-height sheet's glass drew them grey, and they read as
/// switched off.
struct SheetDoneButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("Done")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.text)
        }
        .accessibilityLabel("Done")
    }
}
