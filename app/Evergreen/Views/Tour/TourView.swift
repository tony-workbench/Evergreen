import SwiftUI

/// First open: four screens, each one thing Evergreen does, said in one sentence on its own sky and played once
/// by a small example under it, which then can be tried. The person turns the pages with Next, Back or a swipe; nothing moves on by itself.
struct TourView: View {
    let onDone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var reduceMotion: Bool { Motion.reduced(systemReduceMotion) }
    @State private var page = TourPage.plan
    /// Goes up when an example asks the buddy to react.
    @State private var reactions = 0

    /// The top row with Back and Skip.
    private static let topRow = TapTargetButtonStyle.minSide
    /// The scene's picture, lower than on Today (190) so that the example under it stays on the first screen.
    private static let picture: CGFloat = 170
    /// The page dots, the only ones in the app: the current one is a longer capsule.
    private static let dotSide: CGFloat = 8
    private static let currentDotWidth: CGFloat = 24
    /// How far a drag goes before it counts, and before it turns the page. Only the tour is swiped.
    private static let dragStart: CGFloat = 24
    private static let swipeDistance: CGFloat = 40

    var body: some View {
        ScrollView {
            SceneHero(headline: page.title, sky: page.sky, size: Theme.sceneQuestionSize, buddy: .tour(page.move, fired: reactions, walksIn: page == .plan)) {
                Text(page.line)
                    .font(.body)
                    .foregroundStyle(Theme.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("tour.line")
                example
                    .padding(.top, Theme.sm)
            }
            .environment(\.sceneLayout, SceneLayout(top: Self.topRow + Theme.sm, picture: Self.picture, reachesUp: true, comesAlive: true))
            .overlay(alignment: .top) { topRow }
            .id(page)
            .transition(reduceMotion ? .identity : .opacity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { footer }
        .background(Theme.surface)
        .simultaneousGesture(swipe)
    }

    private var topRow: some View {
        HStack {
            if let back = page.previous {
                Button("Back") { go(to: back) }.accessibilityIdentifier("tour.back")
            }
            Spacer()
            Button("Skip", action: onDone).accessibilityIdentifier("tour.skip")
        }
        .buttonStyle(TapTargetButtonStyle(color: Theme.text))
        .padding(.horizontal, Theme.md)
    }

    /// The app's own small pictures, calendar blocks and answers, enlarged: it plays once, stays on its last picture, and can be tried.
    private var example: some View {
        Group {
            switch page {
            case .plan: TourWeekExample(react: react)
            case .meeting: TourMeetingExample(react: react)
            case .rain: TourAnswerExample(.rain, react: react)
            case .notNow: TourAnswerExample(.notNow, react: react)
            }
        }
        .padding(Theme.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        // The sentence above says it at every size; the example stays whole on one screen.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .contain)
    }

    private var footer: some View {
        VStack(spacing: Theme.md) {
            HStack(spacing: Theme.sm) {
                ForEach(TourPage.allCases, id: \.self) { dot in
                    Capsule()
                        .fill(dot == page ? Theme.text : Theme.controlBorder.opacity(Theme.dimmedOpacity))
                        .frame(width: dot == page ? Self.currentDotWidth : Self.dotSide, height: Self.dotSide)
                }
            }
            .accessibilityHidden(true)
            if let next = page.next {
                Button("Next") { go(to: next) }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityHint(place)
                    .accessibilityIdentifier("tour.next")
            } else {
                Button("Set up my plan", action: onDone)
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityHint(place)
                    .accessibilityIdentifier("tour.start")
            }
        }
        .padding(Theme.md)
        .background(Theme.surface)
    }

    /// What the dots say, for VoiceOver.
    private var place: String { String(localized: "Page \(page.rawValue + 1) of \(TourPage.allCases.count)") }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: Self.dragStart).onEnded { drag in
            guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
            if drag.translation.width < -Self.swipeDistance, let next = page.next { go(to: next) }
            if drag.translation.width > Self.swipeDistance, let back = page.previous { go(to: back) }
        }
    }

    private func react() { reactions += 1 }

    private func go(to next: TourPage) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: Theme.changeSeconds)) { page = next }
    }
}
