import SwiftUI

/// The hairline between rows and over blocks: nothing in the app is separated by a shadow or a box.
struct RuleLine: View {
    var body: some View { Rectangle().fill(Theme.rule).frame(height: Theme.borderWidth) }
}

extension View {
    /// The hairline around a picture, so a pale one still has an edge on the page.
    func hairline(radius: CGFloat) -> some View {
        overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.rule, lineWidth: Theme.borderWidth) }
    }
}
