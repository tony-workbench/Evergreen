import SwiftUI

/// Where a tap happens in a tour example: one soft accent ring that grows and
/// fades each time `fired` goes up. Nothing shows under Reduce Motion.
struct TourPulse: View {
    var fired: Int

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }

    /// The ring at its own size, about a fingertip, and its line.
    private static let side: CGFloat = 24
    private static let line: CGFloat = 3
    /// The ring starts smaller than its own size and has grown past it when it is gone.
    private static let startScale: CGFloat = 0.6
    private static let endScale: CGFloat = 2.2
    /// At its clearest it still lets the words under it through.
    private static let ringOpacity = 0.9
    /// Quick to come, as a tap is, and slower to fade.
    private static let appearSeconds = 0.12
    private static let fadeSeconds = 0.3

    var body: some View {
        Circle()
            .strokeBorder(Theme.accent, lineWidth: Self.line)
            .frame(width: Self.side, height: Self.side)
            .phaseAnimator([0, 1, 2], trigger: fired) { ring, phase in
                ring.scaleEffect(phase == 0 ? Self.startScale : phase == 1 ? 1 : Self.endScale)
                    .opacity(phase == 1 && !reduceMotion ? Self.ringOpacity : 0)
            } animation: { phase in
                phase == 1 ? .easeOut(duration: Self.appearSeconds) : .easeOut(duration: Self.fadeSeconds)
            }
            .accessibilityHidden(true)
    }
}
