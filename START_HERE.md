# Start here

Evergreen is an iPhone app: three agents on the phone plan your workouts around your real week, code checks every plan, and the app moves a workout by itself when a meeting lands on it.

## 1 minute

Watch the first minute of [the walkthrough](docs/demo.mp4): Today opens with one suggestion and why, a tap adds it to the calendar, and the week below shows what is planned. The [README](README.md) has the same story in one screen.

## 5 minutes

No key, no simulator, Node.js 20 or newer:

| Step | Command | You should see |
| --- | --- | --- |
| Check everything | `./verify.sh` | `ALL CHECKS PASSED (10)` |
| Rule checks on 30 weeks | `cd recommend-agent && npm run eval:home` | `30 of 30 weeks hold every guard; 5 of 5 bars hold on AFTER.` |
| The three engines together | `cd contract && npm run check` | `week parts: 13 passed, 0 failed, 0 skipped` |

## 15 minutes

1. Run the app in the simulator (README, [Run it](README.md#run-it)), or with made-up history and no key:
   `xcrun simctl launch booted com.evergreentraining.app -uiTest rain` (rain due on tomorrow's run), `-uiTest home` (a day at home) or `-uiTest runner` (four weeks of runs).
2. `./verify.sh --app` builds the app and runs its unit tests on an iPhone simulator.
3. Read the core, a few hundred lines:
   - `app/Evergreen/Agent/Agents/PlanAgent.swift`: the model proposes a week, `checkPlan` answers, up to two repairs, then the rules' own week.
   - `app/Evergreen/Agent/StandInAgent+SlotDefense.swift`: a meeting on a workout moves it, with no tap.
   - `recommend-agent/src/`: the checks every week must pass.

## What to check

Unit tests run with `xcodebuild test -project app/Evergreen.xcodeproj -scheme Evergreen -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO -only-testing:EvergreenTests/<Test>`.

| What | Where to see it | Command or test |
| --- | --- | --- |
| Idea: a plan that survives the week | README first screen, [FEATURES](docs/FEATURES.md) | |
| Autonomy: a meeting lands on a workout | Today after a calendar change; `-uiTest runner` | `MeetingMoveTests`, `SlotDefenseTests` |
| Autonomy: rain is due on a run | Today's rain card; `-uiTest rain` | `RainCheckTests` |
| Autonomy: reminders until done, breaks on a wet afternoon | `-uiTest home` | `WorkoutRemindersTests` |
| Asks first before anything that can't be undone | Forget in What I remember | `MemoryAgentTests`, `PrivacyTests` |
| Technical: code checks what the model proposes | `PlanAgent.swift` | `PlanAgentTests`, `PlanCheckTests`, `npm run eval:home` |
| Tool use: the AI service you choose, Apple Health, Calendar, Open-Meteo, Apple Maps, Screen Time | [How it works](docs/ARCHITECTURE.md) | `GeminiClientTests`, `ChatClientTests`, `CalendarWritesTests`, `RainCheckTests`, `EarnedTimeTests` |
| Memory: built daily from data, "Not now" stops a habit | What I remember | `memory-agent` tests, `MemoryEngineTests`, `DeclineAndRestoreTests` |
| Privacy: only the AI service you chose and the forecast are reached; no key in logs | README, What leaves your phone | `OutboundHostsTests`, `PrivacyTests`, `NoKeyTests`; secret scan in `./verify.sh` |
| Works without a key | `-uiTest runner -uiNoKey YES` | `NoKeyTests` |
| Presentation | [Walkthrough](docs/demo.mp4), [screens](docs/screenshots) | `UserFacingWordsTests` |

## Required items

| Item | Where |
| --- | --- |
| Source code | This repository |
| Walkthrough video | [docs/demo.mp4](docs/demo.mp4) |
| How to run it from zero | [README](README.md#run-it) |
| One-command check | [verify.sh](verify.sh), run on every push by [CI](.github/workflows/verify.yml) |
| Licence | [LICENSE](LICENSE) (MIT) and [NOTICE](NOTICE) |
