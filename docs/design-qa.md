# Screen checks

What to look at before a change to a screen is merged. The rules themselves are in the [design guide](design/DESIGN.md). Use a seeded launch, so that nothing real is in a picture:

```sh
xcrun simctl launch booted com.evergreentraining.app -uiTest home -uiScreen week
```

## Screens and states

Always look at the changed screen in each state it has, not only the full one.

| Screen | How to open | Normal | Main interaction | Empty, error, offline | Other |
| --- | --- | --- | --- | --- | --- |
| Tour | `-uiTest empty -uiScreen onboarding` | Four pages | Next, Back, tap the example | | Reduce Motion: still, everything shown |
| First setup | `-uiScreen permissions`, `train`, `noticed`, `connect` | Each row | Allow, choose, paste a key | Refused permission; refused key | With and without Google |
| Today | `-uiTest runner` | Suggestion on top | Add, Undo, Not now, Why | `-uiNoKey YES`; `-uiTest empty`; calendar off | `-uiTest rain`, `-uiTest shoes`, `-uiTest clash`, workout done |
| Ask | `-uiAsk "Move tomorrow's run to 4 PM"` | Preview | Confirm, cancel, second question | Too long; service not reached | A card that asks before forgetting |
| This week | `-uiTest home -uiScreen week` | Table | Pick a time, open a day | `-uiOfflineFor 30`; could not be worked out | Rest and out days |
| Workout | `-uiTest home -uiTestRoute session` | First movement | Done, rest, Too hard, Swap, Skip, Finish | Offline line | New movement, backpack weight, no picture |
| What I remember | `-uiTest runner -uiScreen memory` | List | Stop, Restore, Forget | Nothing yet; could not be read | |
| Settings, My rules | `-uiScreen settings`, `rules` | All rows | Switches, model list, hours | Crossed hours; refused key | Version and build at the foot |

The buttons, rows and badges side by side: `-uiTest runner -uiScreen gallery`.

## For each of them

- [ ] iPhone 17e or the smallest one you have, and the largest: nothing cut off or under the home indicator
- [ ] Light and dark: text, outlines, switches and the send button can all be seen
- [ ] The largest accessibility text size: words stay whole, buttons can be reached by scrolling
- [ ] VoiceOver reads each control's name and state, in the order it is seen
- [ ] Only the guide's colours, type, spacing and components
- [ ] One thing is clearly first; nothing is said twice
- [ ] Words: plain, first person, no exclamation of praise for nothing done
- [ ] After a sheet or card closes, nothing of it stays behind; tapping fast doesn't do it twice
- [ ] Coming back from another app shows the present state, and a countdown the right time

`AccessibilityUITests` runs Xcode's audit on Today, the workout page, the week and My rules, and goes through the main path at the largest text size. It can't say whether a screen looks right.

## Motion

Look at a change to motion three times: as it is, with Reduce Motion on, and in a **Release** build, where timing differs. On a real iPhone for anything with the buddy or the countdown. Attach 10 to 20 seconds of recording or the key frames: start, middle, end.

- [ ] It starts from what was touched and ends still
- [ ] It can be interrupted, and a second tap doesn't queue
- [ ] With Reduce Motion the same information is there at once

## Writing it down

In the pull request: before and after for each state, then the differences in two lists, **meant** and **not meant**. A difference that isn't meant is fixed or becomes an issue. There is no automatic comparison of screenshots yet; this list is the comparison.
