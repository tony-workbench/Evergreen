import CoreText
import SwiftUI

/// Tokens from docs/design/DESIGN.md, whose front matter has the same names in kebab case, except that a corner's name
/// drops its "radius" (`radiusSmall` is `small` under `rounded`); app/scripts/check-design-tokens.mjs compares the two.
/// A value used twice for the same job belongs here; one used once is a private constant where it is used.
/// Words are ink, what can be tapped is coral, and the skies (Sky.swift) carry the rest of the colour; green is only
/// the pine buddy and "done". Colors live in Assets.xcassets with their light and dark values.
enum Theme {
    // Colors
    static let surface = Color(.surface)
    static let card = Color(.card)
    static let text = Color(.text)
    static let textMuted = Color(.textMuted)
    /// Words and outlines that can be tapped.
    static let accent = Color(.accent)
    /// The fill of a screen's main button, with `onAccent` words on it in both modes.
    static let action = Color(.action)
    static let onAccent = Color(.onAccent)
    /// A workout on the week's calendar.
    static let planned = Color(.planned)
    /// The ground behind a movement's picture.
    static let panel = Color(.panel)
    static let rule = Color(.rule)
    /// The outline of a secondary button: at least 3:1 against the surface and cards, light and dark (6.1:1 and 7.5:1),
    /// where `rule` (about 1.2:1) is only for lines between rows.
    static let controlBorder = Color(.textMuted)
    /// The hairline: outlines and the lines between rows (`RuleLine`).
    static let borderWidth: CGFloat = 1
    /// The dashed outline of what is only suggested or proposed: a dash, then a gap.
    static let dashLength: CGFloat = 4
    static let dashGap: CGFloat = 3
    static let dash = [dashLength, dashGap]
    static let success = Color(.success)
    static let warning = Color(.warning)
    /// A switch that is on. Its own colour because the knob is white in both modes: at least 3:1 against the knob and the
    /// card in light and dark, where the accent is too pale for a white knob in dark.
    static let switchOn = Color(.switchOn)

    /// The words in an empty field, readable at 4.5:1 where the system's own grey isn't.
    static func prompt(_ words: LocalizedStringKey) -> Text { Text(words).foregroundStyle(textMuted) }
    @_disfavoredOverload
    static func prompt(_ words: String) -> Text { Text(verbatim: words).foregroundStyle(textMuted) }

    // Spacing (8pt grid)
    /// Between a title and its line under it.
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32

    // Rows
    /// A summary line inside a block that takes the tap as a whole (Settings › My rules), so shorter than a tap target.
    static let summaryRowHeight: CGFloat = 36

    // Radius
    /// The small bars and marks inside a picture of the week.
    static let radiusMark: CGFloat = 4
    static let radiusSmall: CGFloat = 8
    /// A day's block in the week picture.
    static let radiusBlock: CGFloat = 10
    static let radiusButton: CGFloat = 14
    static let radiusCard: CGFloat = 20

    // Type (the agent's voice: see AgentFont)
    /// Letter spacing of the agent's voice, as a share of its size.
    static let agentTracking: CGFloat = -0.01
    /// A page's own title in the agent's voice (scaled with Dynamic Type from the title style).
    static let pageTitleSize: CGFloat = 30
    /// Today's statement and the other heroes at Large Title size (scaled from the large title style).
    static let heroTitleSize: CGFloat = 34
    /// A question on a scene, two or three lines long.
    static let sceneQuestionSize: CGFloat = 30
    /// A hero card's question ("Rain at 7 tomorrow…") and other two-line headlines.
    static let questionTitleSize: CGFloat = 22
    /// A number read from across the room, like the rest countdown (scaled from the large title style).
    static let bigNumberSize: CGFloat = 64
    /// The one large number a screen states, like a short break's time left (scaled from the
    /// large title style).
    static let statementSize: CGFloat = 56
    /// How far a word in a narrow day of the week shrinks before it is cut.
    static let smallestWordScale: CGFloat = 0.7

    // Opacity
    /// A plain or outlined button dims to this while pressed; a filled one to `pressedFilledOpacity`.
    static let pressedOpacity: Double = 0.6
    static let pressedFilledOpacity: Double = 0.8
    /// Not the current one, or on hold: the tour's other page dots, a suggestion while it is being added.
    static let dimmedOpacity: Double = 0.4
    /// A mark kept in the background: an unmarked day's dot, the place a moved workout leaves.
    static let faintOpacity: Double = 0.5

    // Motion
    /// One change on a screen, like a turned page or a block that fills.
    static let changeSeconds: Double = 0.25

    // The optional font
    /// A builder can add this font's file; the repository has none, so a clean clone speaks in SF Rounded Bold.
    static let agentFontName = "GeneralSans-Semibold"

    /// Whether that font is in the app. Read after `registerFonts()` runs at launch.
    static let hasAgentFont: Bool = {
        // Any size will do: only the name is read.
        let font = CTFontCreateWithName(agentFontName as CFString, 0, nil)
        return CTFontCopyPostScriptName(font) as String == agentFontName
    }()

    /// Registers any font files bundled in the app (drop GeneralSans-Semibold.otf
    /// into app/Evergreen/Resources/Fonts), so no Info.plist entry is needed.
    static func registerFonts() {
        let urls = ["otf", "ttf"].flatMap { Bundle.main.urls(forResourcesWithExtension: $0, subdirectory: nil) ?? [] }
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
