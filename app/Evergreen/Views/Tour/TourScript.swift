import SwiftUI

/// Plays a tour example's steps in order: wait, then change something with a
/// short ease-out. Under Reduce Motion there's no waiting and no animation,
/// so the example shows its final state straight away.
@MainActor
struct TourScript {
    let reduceMotion: Bool

    func wait(_ seconds: Double) async {
        if !reduceMotion { try? await Task.sleep(for: .seconds(seconds)) }
    }

    func change(_ seconds: Double = Theme.changeSeconds, _ body: () -> Void) {
        if reduceMotion { body() } else { withAnimation(.easeOut(duration: seconds), body) }
    }
}
