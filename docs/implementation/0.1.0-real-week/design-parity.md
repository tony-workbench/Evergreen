# Design parity

How version 0.1.0 (2) compares with the [design guide](../../design/DESIGN.md). There is no outside design file: the guide and the screens before the change are what we compare with.

Read from the code and its tests on 2026-12-21. It isn't a comparison of pictures on a phone; that is still to be done with [the screen checks](../../design-qa.md).

| Part | Matches | How we know | Open |
| --- | --- | --- | --- |
| Colours in light and dark | Yes | `ColourContrastTests`; colours come from the asset catalog | |
| Type and largest text size | Yes | `AccessibilityUITests` goes through the main path | Looks at that size, by eye |
| Buttons, cards, rows | Yes | The shared styles in `Design/` | |
| Scenes and the buddy | Built as described | Seeded launches | Timing in a Release build, on a phone |
| Reduce Motion | Yes for the first-setup lines | `FlowUITests.testNoticedLinesAppearAtOnceWithReduceMotion` | The scenes, by eye |
| Words | Yes | `PlainWordsTests`, `UserFacingWordsTests` | A reader who doesn't know the app |
| Pictures in `docs/screenshots/` | Taken before this change | | New lines for calendar and storage problems aren't in them |
| Languages | English only | | |
