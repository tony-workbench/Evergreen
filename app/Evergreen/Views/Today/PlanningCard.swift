import SwiftUI

/// Today's hero while the week is being planned: the shape of the card to come, with the buddy thinking.
struct PlanningCard: View {
    /// After `slowSeconds`, one calm line says it is still going.
    @State private var slow = false
    @Environment(AppModel.self) private var model

    /// The grey shapes of the lines to come.
    private static let shapes: [CGFloat] = [220, 170]
    private static let shapeHeight: CGFloat = 28
    /// How long planning goes on before the card says so.
    private static let slowSeconds = 6.0

    var body: some View {
        SceneHero(headline: String(localized: "Planning your week…"), sky: model.sky(for: nil), buddy: .walking) {
            Text(slow ? "Still planning…" : "From your routine, your sleep and your calendar.")
                .font(.body)
                .foregroundStyle(Theme.textMuted)
            ForEach(Self.shapes, id: \.self) { width in
                RoundedRectangle(cornerRadius: Theme.radiusSmall)
                    .fill(Theme.rule)
                    .frame(maxWidth: width)
                    .frame(height: Self.shapeHeight)
                    .accessibilityHidden(true)
            }
        }
        .padding(.bottom, Theme.sm)
        .accessibilityElement(children: .combine)
        .task {
            try? await Task.sleep(for: .seconds(Self.slowSeconds))
            if !Task.isCancelled { slow = true }
        }
    }
}
