import SwiftUI

/// A movement's picture without its frame, for a list of movements; nothing for one without a picture yet.
struct MovementThumb: View {
    let move: Movement
    var height: CGFloat = 96

    var body: some View {
        if let name = move.images?.first, let image = MovementPicture.load(name) {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(height: height)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusButton, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}
