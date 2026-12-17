import SwiftUI
import Testing
import UIKit

@testable import Evergreen

/// The controls' colours, measured in light and dark (WCAG: 3:1 for controls, 4.5:1 for words).
@MainActor
struct ColourContrastTests {
    @Test(arguments: [UIUserInterfaceStyle.light, .dark])
    func controlsAndTheirWordsStandOut(style: UIUserInterfaceStyle) {
        #expect(contrast(.white, Theme.switchOn, style) >= 3, "a switch's knob on its track")
        for ground in [Theme.surface, Theme.card] {
            #expect(contrast(Theme.switchOn, ground, style) >= 3, "a switch that is on")
            #expect(contrast(Theme.action, ground, style) >= 3, "a main button")
            #expect(contrast(Theme.accent, ground, style) >= 4.5, "words that can be tapped")
            #expect(contrast(Theme.success, ground, style) >= 4.5, "what is done")
            #expect(contrast(Theme.controlBorder, ground, style) >= 3, "an outlined button")
            #expect(contrast(Theme.textMuted, ground, style) >= 4.5, "words on a button not ready yet")
            #expect(contrast(Theme.text, ground, style) >= 4.5, "words on an outlined button")
        }
        #expect(contrast(Theme.onAccent, Theme.action, style) >= 4.5, "words on a main button")
        #expect(contrast(Theme.onAccent, Theme.planned, style) >= 4.5, "words on a workout in the calendar")
    }

    /// The headline always sits on the sky's first colour (SkyPicture keeps what it draws under it).
    @Test(arguments: Sky.allCases, [UIUserInterfaceStyle.light, .dark])
    func headlinesStandOutOnEverySky(sky: Sky, style: UIUserInterfaceStyle) {
        #expect(contrast(Theme.text, sky.palette(dark: style == .dark).bands[0], style) >= 7)
        #expect(contrast(.white, sky.wordHill(dark: style == .dark), style) >= 4.5, "words on a day's small picture")
    }

    @Test func theSkyFollowsTheHour() {
        #expect([4, 7, 9].allSatisfy { Sky.at(hour: $0) == .morning })
        #expect([10, 12, 15].allSatisfy { Sky.at(hour: $0) == .noon })
        #expect([16, 18, 23, 0, 3].allSatisfy { Sky.at(hour: $0) == .evening })
        #expect(Sky.at(clock: "07:30") == .morning)
    }

    private func contrast(_ first: Color, _ second: Color, _ style: UIUserInterfaceStyle) -> Double {
        let pair = [luminance(first, style), luminance(second, style)].sorted()
        return (pair[1] + 0.05) / (pair[0] + 0.05)
    }

    private func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style)).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let linear = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
