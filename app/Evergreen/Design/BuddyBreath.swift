import SwiftUI

/// The pine buddy at rest: a breath so slow and small that it is felt more than seen. The one motion in the app that
/// goes on by itself. It stops off screen, in the background and under Reduce Motion.
enum BuddyBreath {
    /// In and out.
    static let seconds = 4.2
    /// How much larger the buddy is with a full breath, and how far it comes up, in points.
    static let growth: CGFloat = 0.012
    static let lift: CGFloat = 1.5
    /// How long it takes to stand still again.
    static let settleSeconds = 0.2
}

extension View {
    /// Breathes while `resting`, unless the person asked for less motion.
    func breathing(_ resting: Bool = true) -> some View { modifier(Breathing(resting: resting)) }
}

private struct Breathing: ViewModifier {
    let resting: Bool

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var full = false

    private var on: Bool { resting && scenePhase == .active && Motion.breathes(systemReduceMotion) }

    func body(content: Content) -> some View {
        // Only the breath itself is animated, never where the buddy is laid out.
        content
            .animation(
                on
                    ? .easeInOut(duration: BuddyBreath.seconds / 2).repeatForever(autoreverses: true)
                    : .easeOut(duration: BuddyBreath.settleSeconds)
            ) { buddy in
                buddy
                    .scaleEffect(full ? 1 + BuddyBreath.growth : 1, anchor: .bottom)
                    .offset(y: full ? -BuddyBreath.lift : 0)
            }
            .onAppear { full = on }
            .onDisappear { full = false }
            .onChange(of: on) { _, now in full = now }
    }
}
