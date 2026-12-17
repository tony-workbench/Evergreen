import SwiftUI

/// The agent's voice: SF Rounded Bold (or General Sans, when a builder added its file) at a size from
/// docs/design/DESIGN.md, a little tighter than usual, scaled with Dynamic Type relative to a text style.
/// `@ScaledMetric` reads the view's own text size, so it updates when the setting changes while the app is open.
struct AgentFont: ViewModifier {
    @ScaledMetric private var size: Double

    init(size: Double, relativeTo style: Font.TextStyle) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    func body(content: Content) -> some View {
        content.font(
            Theme.hasAgentFont
                ? .custom(Theme.agentFontName, fixedSize: size)
                : .system(size: size, weight: .bold, design: .rounded)
        )
        .tracking(size * Theme.agentTracking)
    }
}

extension View {
    func agentFont(_ size: Double, relativeTo style: Font.TextStyle) -> some View {
        modifier(AgentFont(size: size, relativeTo: style))
    }
}
