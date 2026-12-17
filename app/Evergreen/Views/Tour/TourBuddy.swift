import SwiftUI

/// The pine buddy on the tour's hills. It reacts once to each example
/// with one of its own motions (a wave, a single hop, or the full cheer) and
/// stays the way the motion ended, only breathing. Under Reduce Motion it just stands.
struct TourBuddy: View {
    enum Move {
        case wave, hop, celebrate

        var seconds: Double {
            switch self {
            case .wave: BuddyWave.greeting
            case .hop: CelebratingBuddy.hopTime
            case .celebrate: CelebratingBuddy.cheerTime
            }
        }
    }

    var move: Move
    /// Goes up each time the example wants the reaction.
    var fired: Int
    /// Comes in from the left on its own feet when it appears.
    var walksIn = false

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var start: Date?
    @State private var playing = Move.hop
    @State private var cameAt: Date?
    /// How it stands once a motion is over: the way the motion ended.
    @State private var last = PineBuddy.Pose.standing

    /// How long it takes to walk in.
    private static let walkSeconds = 1.5
    /// How far off its place it starts, past the screen's edge.
    private static let walkFrom: CGFloat = -150
    private static let stepsPerSecond = 1.6

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / Motion.framesPerSecond, paused: start == nil && cameAt == nil)) { timeline in
            if let cameAt, !reduceMotion {
                let time = timeline.date.timeIntervalSince(cameAt)
                PineBuddy(pose: .walking, stride: sin(time * 2 * .pi * Self.stepsPerSecond))
                    .offset(x: Self.walkFrom * max(0, 1 - time / Self.walkSeconds))
            } else if let start, !reduceMotion {
                let time = timeline.date.timeIntervalSince(start)
                switch playing {
                case .wave:
                    let (raise, swing) = BuddyWave.arm(at: time)
                    PineBuddy(pose: .waving, raise: raise, wave: swing)
                case .hop, .celebrate:
                    let (hop, squash) = CelebratingBuddy.motion(at: time)
                    PineBuddy(pose: .celebrating, hop: hop, squash: squash)
                }
            } else {
                PineBuddy(pose: last)
            }
        }
        .breathing(start == nil && cameAt == nil)
        .accessibilityHidden(true)
        .contentShape(.rect)
        .onTapGesture { play(.hop) }
        .task {
            guard walksIn, !reduceMotion else { return }
            cameAt = Date()
            try? await Task.sleep(for: .seconds(Self.walkSeconds))
            cameAt = nil
        }
        .onChange(of: fired) { play(move) }
    }

    private func play(_ move: Move) {
        let now = Date()
        (start, playing) = (now, move)
        Task {
            try? await Task.sleep(for: .seconds(move.seconds))
            // Another motion may have begun since.
            guard start == now else { return }
            last = move == .wave ? .waving : .cheering
            start = nil
        }
    }
}
