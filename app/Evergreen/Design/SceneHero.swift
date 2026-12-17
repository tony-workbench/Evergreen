import SwiftUI

/// How a scene is laid out where it stands: full width at the top of a screen, smaller and rounded inside a page.
struct SceneLayout {
    /// Room kept above the headline, for Today's top bar.
    var top: CGFloat = Theme.md
    /// The height of the drawn part, under the headline.
    var picture: CGFloat = 190
    /// The side margin of the headline and of what follows the scene.
    var side: CGFloat = Theme.md
    var corner: CGFloat = 0
    /// On a scrolling page the sky goes on upwards, behind the status bar and a pull to refresh.
    var reachesUp = false
    /// The scene comes alive as it opens: the sun comes up and rain keeps falling. For the tour.
    var comesAlive = false
}

extension EnvironmentValues {
    @Entry var sceneLayout = SceneLayout()
}

/// A screen's one message: a headline on the sky of the workout it is about, the buddy on the hills, and under the
/// picture whatever answers it.
struct SceneHero<Content: View>: View {
    let headline: String
    let sky: Sky
    var size: CGFloat = Theme.heroTitleSize
    /// A shorter picture, for a hero with a lot under it.
    var compact = false
    var buddy: SceneBuddy.Mood = .greeting
    @ViewBuilder let content: Content

    @Environment(\.sceneLayout) private var layout
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var textSize

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    /// Reduce Motion, or a UI test's `-reduceMotion` (Design/Motion.swift).
    private var still: Bool { !layout.comesAlive || Motion.reduced(systemReduceMotion) }
    @State private var rise: CGFloat = 0
    @State private var fall: CGFloat = 0

    private static var sunriseSeconds: Double { 1.4 }
    private static var rainSeconds: Double { 1.8 }
    private static var compactShare: CGFloat { 0.7 }
    /// At the accessibility text sizes the words need the room more than the picture does.
    private static var largeTextShare: CGFloat { 0.75 }
    /// The buddy's height, its place from the left and how far its feet are above the bottom, as shares of the picture.
    private static var buddyShare: CGFloat { 0.8 }
    private static var buddyLeft: CGFloat { 0.22 }
    private static var buddyFeet: CGFloat { 0.08 }
    /// How far up the sky goes on.
    private static var reach: CGFloat { 1000 }

    private var picture: CGFloat { layout.picture * (compact ? Self.compactShare : 1) * (textSize.isAccessibilitySize && !compact ? Self.largeTextShare : 1) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.md) {
            scene
            VStack(alignment: .leading, spacing: Theme.sm) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, layout.corner == 0 ? layout.side : 0)
        }
    }

    private func comeAlive() {
        guard !still else { return }
        withAnimation(.easeOut(duration: Self.sunriseSeconds)) { rise = 1 }
        if sky == .rain { withAnimation(.linear(duration: Self.rainSeconds).repeatForever(autoreverses: false)) { fall = 1 } }
    }

    private var scene: some View {
        // The headline and the room for the picture are two views, so VoiceOver's frame holds only the words.
        VStack(alignment: .leading, spacing: 0) {
            Text(headline)
                .agentFont(size, relativeTo: .largeTitle)
                .foregroundStyle(Theme.text)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("scene.headline")
            Color.clear
                .frame(height: picture + Theme.sm)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, layout.side)
        .padding(.top, layout.top)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SkyPicture(sky: sky, picture: picture, rise: still ? 1 : rise, fall: still ? 0 : fall))
        .onAppear(perform: comeAlive)
        .overlay(alignment: .bottomLeading) {
            SceneBuddy(mood: buddy)
                .frame(height: picture * Self.buddyShare)
                .padding(.leading, picture * Self.buddyLeft)
                .padding(.bottom, picture * Self.buddyFeet)
        }
        .clipShape(RoundedRectangle(cornerRadius: layout.corner, style: .continuous))
        .background(alignment: .top) {
            if layout.reachesUp {
                sky.palette(dark: scheme == .dark).bands[0]
                    .frame(height: Self.reach)
                    .offset(y: 1 - Self.reach)
                    .accessibilityHidden(true)
            }
        }
    }
}
