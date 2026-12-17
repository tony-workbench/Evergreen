import SwiftUI

/// The pine buddy on a scene's hills. It waves when the scene opens, cheers when a workout is done or added, and walks
/// while something is being worked out. Tapping it opens "What I remember".
struct SceneBuddy: View {
    enum Mood: Equatable {
        case greeting, walking, cheering
        /// On the tour: one motion each time `fired` goes up; on its first page the buddy walks in.
        case tour(TourBuddy.Move, fired: Int, walksIn: Bool)
    }

    var mood: Mood = .greeting

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @Environment(\.scenePhase) private var scenePhase
    /// When the buddy started waving; restarted when the scene appears.
    @State private var start = Date()
    @State private var cheeredAt: Date?
    /// True once the buddy is standing and nothing is moving.
    @State private var settled = false
    @State private var onScreen = false
    @State private var showMemory = false

    static let cheer = 2.2
    /// How often the buddy is drawn while it moves.
    private static let framesPerSecond = 30.0

    var body: some View {
        switch mood {
        case .walking: WalkingBuddy().accessibilityHidden(true)
        case .tour(let move, let fired, let walksIn): TourBuddy(move: move, fired: fired, walksIn: walksIn)
        case .cheering: figure.accessibilityHidden(true)
        case .greeting: button
        }
    }

    private var button: some View {
        Button { showMemory = true } label: { figure }
            .buttonStyle(RowPressStyle())
            .accessibilityLabel("Pine buddy")
            .accessibilityHint("Opens What I remember")
            .accessibilityIdentifier("today.buddy")
            .sheet(isPresented: $showMemory) { MemoryView() }
    }

    /// Drawn by the clock only while it moves.
    private var figure: some View {
        TimelineView(.animation(minimumInterval: 1 / Self.framesPerSecond, paused: settled || !onScreen || scenePhase != .active)) { timeline in
            pose(at: timeline.date)
        }
        .onAppear(perform: appeared)
        .onDisappear { onScreen = false }
        .onChange(of: model.celebration) { startCheer() }
    }

    private func appeared() {
        onScreen = true
        if mood == .cheering { startCheer(); return }
        start = Date()
        settle(after: BuddyWave.greeting)
    }

    private func startCheer() {
        cheeredAt = Date()
        settle(after: Self.cheer)
    }

    /// Waving, cheering or standing, by the time.
    @ViewBuilder private func pose(at date: Date) -> some View {
        if reduceMotion || settled {
            PineBuddy(pose: mood == .cheering ? .cheering : .standing)
        } else if let cheeredAt, date.timeIntervalSince(cheeredAt) < Self.cheer {
            let (hop, squash) = CelebratingBuddy.motion(at: date.timeIntervalSince(cheeredAt))
            PineBuddy(pose: .celebrating, hop: hop, squash: squash)
        } else if date.timeIntervalSince(start) < BuddyWave.greeting {
            let (raise, swing) = BuddyWave.arm(at: date.timeIntervalSince(start))
            PineBuddy(pose: .waving, raise: raise, wave: swing)
        } else {
            PineBuddy(pose: .standing)
        }
    }

    /// Stops the clock once the current motion is over, so nothing runs while the buddy stands.
    private func settle(after seconds: Double) {
        settled = false
        Task {
            try? await Task.sleep(for: .seconds(seconds + 0.1))
            if cheeredAt.map({ Date().timeIntervalSince($0) >= Self.cheer }) ?? true { settled = true }
        }
    }
}
