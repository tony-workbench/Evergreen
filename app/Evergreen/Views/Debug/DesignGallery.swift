#if DEBUG
    import SwiftUI

    /// Debug builds only: the shared parts of docs/design/DESIGN.md on one page, drawn by the app's own code, so what the
    /// guide says can be looked at. In Xcode's preview, or on a phone with `-uiTest home -uiScreen gallery`.
    struct DesignGallery: View {
        @State private var isOn = true

        private static let colors: [(name: String, color: Color)] = [
            ("surface", Theme.surface), ("card", Theme.card), ("panel", Theme.panel), ("rule", Theme.rule),
            ("text", Theme.text), ("text-muted", Theme.textMuted), ("accent", Theme.accent), ("action", Theme.action),
            ("on-accent", Theme.onAccent), ("planned", Theme.planned), ("success", Theme.success), ("warning", Theme.warning),
            ("switch-on", Theme.switchOn),
        ]
        private static let spaces: [(name: String, size: CGFloat)] = [
            ("xxs", Theme.xxs), ("xs", Theme.xs), ("sm", Theme.sm), ("md", Theme.md), ("lg", Theme.lg), ("xl", Theme.xl),
        ]
        private static let radii: [(name: String, size: CGFloat)] = [
            ("mark", Theme.radiusMark), ("small", Theme.radiusSmall), ("block", Theme.radiusBlock),
            ("button", Theme.radiusButton), ("card", Theme.radiusCard),
        ]
        private static let swatch: CGFloat = 56
        private static let buddy: CGFloat = 120
        private static let grid = [GridItem(.adaptive(minimum: 88), alignment: .topLeading)]

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.lg) {
                    part("Colour") { colours }
                    part("Type") { type }
                    part("Spacing and corners") { sizes }
                    part("Buttons") { buttons }
                    part("Small parts") { smallParts }
                    part("The buddy") { buddies }
                }
                .padding(Theme.md)
            }
            .background(Theme.surface)
        }

        private func part(_ title: String, @ViewBuilder content: () -> some View) -> some View {
            VStack(alignment: .leading, spacing: Theme.sm) {
                Text(verbatim: title).font(.footnote).foregroundStyle(Theme.textMuted).accessibilityAddTraits(.isHeader)
                RuleLine()
                content()
            }
        }

        private func name(_ words: String) -> some View {
            Text(verbatim: words).font(.caption).foregroundStyle(Theme.textMuted)
        }

        private var colours: some View {
            LazyVGrid(columns: Self.grid, alignment: .leading, spacing: Theme.sm) {
                ForEach(Self.colors, id: \.name) { item in
                    VStack(alignment: .leading, spacing: Theme.xs) {
                        RoundedRectangle(cornerRadius: Theme.radiusSmall).fill(item.color)
                            .frame(height: Self.swatch)
                            .hairline(radius: Theme.radiusSmall)
                        name(item.name)
                    }
                }
            }
        }

        @ViewBuilder private var type: some View {
            Text(verbatim: "Hero title").agentFont(Theme.heroTitleSize, relativeTo: .largeTitle)
            Text(verbatim: "Page title").agentFont(Theme.pageTitleSize, relativeTo: .title)
            Text(verbatim: "Question").agentFont(Theme.questionTitleSize, relativeTo: .title2)
            Text(verbatim: "Body").font(.body)
            Text(verbatim: "Footnote").font(.footnote)
        }

        @ViewBuilder private var sizes: some View {
            ForEach(Self.spaces, id: \.name) { item in
                HStack(spacing: Theme.sm) {
                    Rectangle().fill(Theme.accent).frame(width: item.size, height: Theme.sm)
                    name("\(item.name) \(Int(item.size))")
                }
            }
            HStack(spacing: Theme.sm) {
                ForEach(Self.radii, id: \.name) { item in
                    VStack(spacing: Theme.xs) {
                        Color.clear.frame(width: Self.swatch, height: Self.swatch).hairline(radius: item.size)
                        name("\(item.name) \(Int(item.size))")
                    }
                }
            }
        }

        @ViewBuilder private var buttons: some View {
            Button {
            } label: {
                Text(verbatim: "Primary")
            }.buttonStyle(PrimaryButtonStyle())
            Button {
            } label: {
                Text(verbatim: "Ghost")
            }.buttonStyle(GhostButtonStyle())
            HStack(spacing: Theme.lg) {
                Button {
                } label: {
                    Text(verbatim: "Text")
                }.buttonStyle(TapTargetButtonStyle())
                Button(role: .destructive) {
                } label: {
                    Text(verbatim: "Destructive")
                }.buttonStyle(TapTargetButtonStyle())
                Button {
                } label: {
                    Text(verbatim: "Off")
                }.buttonStyle(TapTargetButtonStyle()).disabled(true)
            }
            Button {
            } label: {
                Text(verbatim: "Outlined")
            }.buttonStyle(TapTargetButtonStyle(outlined: true))
        }

        @ViewBuilder private var smallParts: some View {
            Badge(text: "Moved")
            DayDots(marked: [0, 2, 4])
            DayDots(marked: [1, 3]) { _ in }
            EvergreenSwitch(verbatim: "Switch", isOn: $isOn)
            NoteRow(words: Text(verbatim: "A quiet line with what can be done about it.")) {
                Button {
                } label: {
                    Text(verbatim: "Undo")
                }
            }
            WarningLine(words: "What didn’t go through.")
            SkyTile(sky: .morning)
        }

        @ViewBuilder private var buddies: some View {
            HStack(spacing: Theme.md) {
                PineBuddy(pose: .standing).frame(height: Self.buddy).breathing()
                PineBuddy(pose: .waving).frame(height: Self.buddy)
                CelebratingBuddy().frame(height: Self.buddy)
            }
            LoadingView("Working out the week…")
        }
    }

    #Preview("Light") { DesignGallery() }
    #Preview("Dark") { DesignGallery().preferredColorScheme(.dark) }
#endif
