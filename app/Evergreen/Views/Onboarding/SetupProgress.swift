import SwiftUI

/// "Step 2 of 4" over the setup pages, with one bar a step, as on the workout page.
struct SetupProgress: View {
    let step: Int
    let total: Int

    init(step: Int, of total: Int) {
        self.step = step
        self.total = total
    }

    /// A thin line: it says how far, and is not tapped.
    private static let barHeight: CGFloat = 4

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.sm) {
            HStack(spacing: Theme.xs) {
                ForEach(1...max(total, 1), id: \.self) { bar in
                    Capsule().fill(bar <= step ? Theme.text : Theme.rule).frame(height: Self.barHeight)
                }
            }
            Text("Step \(step) of \(total)").font(.footnote).foregroundStyle(Theme.textMuted)
        }
        .padding(.horizontal, Theme.md)
        .padding(.top, Theme.md)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step) of \(total)")
        .accessibilityIdentifier("setup.progress")
    }
}
