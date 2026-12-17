# Evergreen iOS app

SwiftUI and SwiftData, iOS 18+, iPhone portrait, Swift 6. What the product does is in the [root README](../README.md), the visual rules in [the design guide](../docs/design/DESIGN.md), the daily loop in [docs/ARCHITECTURE.md](../docs/ARCHITECTURE.md), and every shared value in [contract/AGENTS.md](../contract/AGENTS.md).

## Run it

1. Open `app/Evergreen.xcodeproj` in Xcode.
2. Choose an iPhone simulator and press Run. For a real phone, first choose your team under Signing & Capabilities (the project ships with none set) and change the bundle identifiers to your own.
3. A fresh install opens on the tour, asks for Calendar, Health and Notifications, asks how you train, shows "What I noticed", and asks for an AI service and its key ("Connect your AI"; it can be put off). Then Today.

When it doesn't build, sign or show up, and how to get it onto an iPhone: [Local development](../LOCAL_DEV.md#when-something-goes-wrong). To see the first run again, delete the app and run it: the first launch of a new install also clears the key and sign-in iOS kept ([the steps](../LOCAL_DEV.md#the-first-run-again)).

**Version and build** stand at the foot of Settings, "0.1.0 (2)". The build number (`CURRENT_PROJECT_VERSION`) goes up by one for every build given to anyone ([Release](../RELEASE.md)).

**The log:** `scripts/app-log.sh`, from the repository root, prints the last two minutes from the booted simulator. The subsystem is `com.evergreentraining.app`. Lines say what failed and its code, never what the person typed.

The key is kept in the Keychain. An unsigned simulator build has no Keychain, so there it is kept sealed in the app's Application Support folder (debug simulator builds only). A debug build launched with `GEMINI_API_KEY` in its environment uses that key for the run, in memory only.

## Google Calendar

Evergreen can read a Google Calendar that isn't on the iPhone. Google asks every app to register first, so a build needs its own client id:

1. In the [Google Cloud console](https://console.cloud.google.com), make a project and turn on the Google Calendar API.
2. Under Google Auth Platform, set up the consent screen.
   With the audience External and the app in Testing, add your own address as a test user; Google then asks you to sign in again every 7 days. Publishing the app (it needs a home page and a privacy link under Branding) ends that, with a warning page at sign-in until Google has verified it.
3. Under Clients, create one of type iOS with the app's bundle id.
4. Put its id in `app/Local.xcconfig`, which Git leaves out: `GOOGLE_CLIENT_ID = 123-abc.apps.googleusercontent.com`

Then "Connect" shows on the first-setup page, in Settings under What I use, and on Today when the iPhone's calendar is empty. It opens Google's sign-in page in the system's sheet (OAuth with PKCE, no client secret). The sign-in is kept in the Keychain. The code is in `Evergreen/CalendarSync/Google/`.

## Folders

Any file added under `app/Evergreen/` or `app/EvergreenTests/` is in the build automatically (folder-synced groups).

| Folder | What is in it |
| --- | --- |
| `App/` | Entry point, root view, the version line, clearing the Keychain on a new install |
| `Agent/` | The model client (`LLM/`), the router, the agents (`Agents/`), the list of prompts (`Prompts.swift`), the JavaScript host (`JS/`), the hand-offs (`Handoff/`), `Orchestrator.swift` |
| `Memory/` | The memory engine's host and what the app reads from it |
| `Model/` | App state. `AppModel` is the one object the views read; it owns `PlanStore`, `WeekSuggestions`, `AskEvergreen` and `MemoryModel`. `Storage/` is SwiftData, the workout log in it, and the files locked with the phone. `ForgetEverything.swift` is the list of all that is kept |
| `CalendarSync/` | The Evergreen calendar, and reading busy times and event places (`EventReader.swift`, off the main thread; titles are never read), writing events (`EventWriter.swift`), `Google/` |
| `Background/` | Background refresh, the rain and shoe checks (`TriggerCenter.swift`), the debug seeds |
| `Weather/`, `Gear/`, `Health/`, `Notifications/` | The forecast, shoe mileage, Apple Health, notifications |
| `Contract/` | The plan, workout and busy-time shapes behind the agent card |
| `Views/`, `Design/` | Screens and the design system |
| `Resources/` | The three engine bundles and the asset catalog |

The exercise rules: `Model/UserRules.swift` and `HomePlace.swift` hold My rules, `CalendarSync/DayKind.swift` sorts each day into home, out or rest, `Model/HomeWeek.swift` and `AppModel+HomeWeek.swift` keep the week planned day by day, `Model/WorkoutLog.swift` and `AppModel+Workout.swift` record each session (kept in the store by `Storage/KeptWorkoutLog.swift`), `AppModel+WorkoutPage.swift` answers the workout page's buttons, `Views/Workout/` is the workout page (`WorkoutSessionView.swift`, with `WorkoutParts.swift`, `RestCountdown.swift` and `WorkoutFinishPage.swift`), `Views/Week/WeekTableView.swift` the week table, `Notifications/WorkoutReminders.swift` and `AppModel+Reminders.swift` a day at home's reminders, and `Weather/RainSnacks.swift` the short breaks on a rainy afternoon. `Health/WorkoutWriter.swift` saves a finished session to Apple Health as a strength workout.

## How the pieces call each other

The agents never call each other. `Agent/Orchestrator.swift` runs the daily loop and passes typed values between them; `Agent/Handoff/HandOff.swift` does the same conversions as `contract/src/adapt.mjs`.

The three engines are JavaScript bundles run in JavaScriptCore (`Agent/JS/JSBundle.swift`). They hold no web address and cannot reach the network (`OutboundHostsTests`).

| Bundle | Built from | Called from |
| --- | --- | --- |
| `Resources/Memory/memory-phone.js` | `memory-agent/` | `Memory/MemoryEngine.swift` |
| `Resources/Engines/recommend-phone.js` | `recommend-agent/` | `Agent/Agents/BundlePlanRules.swift` |
| `Resources/Engines/calendar-phone.js` | `calendar-planner/` | `Agent/Agents/BundleCalendar.swift` |

After changing an engine, run `npm run build` in its folder and copy its `dist/*.js` over the file in `Resources/`.

The person picks the AI service and model in Settings. `Agent/LLM/AIService.swift` lists the services, their addresses and first models, and `AIConnection` is the one in use. Gemini goes through `GeminiClient.swift`; every other service goes through `ChatClient.swift`, which speaks the chat-completions API and leaves out any option a model refuses. Both send through `AITransport.swift`, which never follows a redirect. Each service, and each custom host, has its own key in the Keychain, so a key only ever goes to the place it was given for. To add a service, add a case to `AIService`.

| Step | Code | What checks the answer |
| --- | --- | --- |
| Sort a typed sentence | `Agent/Router.swift` | A keyword router takes over when the model can't be reached |
| Forget or stop something | `Agent/Agents/MemoryCommand.swift` | Read by code before any model; always asks first |
| Calendar sentence to intent | `Agent/Agents/CalendarAgent.swift` | The calendar engine's intent schema, then `calendarPlan` |
| Plan the week | `Agent/Agents/PlanAgent.swift` | `checkPlan`; problems go back up to twice, then code keeps what passes or uses `recommendWeek` |
| Questions about the plan or memory | `Agent/Agents/PlanTalk.swift`, `MemoryAgent.swift` | Function calling over the app's own data |
| Daily memory update | `Agent/Orchestrator.swift`, `Memory/EngineMemory.swift` | `memoryDailyApply` drops what the facts don't support |
| Replacement shoes | `Agent/Agents/ShoeSearch.swift` | Shown only as "Name: why", with the https pages the search returned |

Three checks run when the app comes forward, when the calendar changes and in a background refresh (`Background/Refresh.swift`); each can be turned off in Settings:

- A meeting lands on an added workout: Today and one notification ask whether to move it to the nearest free time (`Agent/StandInAgent+SlotDefense.swift`, `Model/AppModel+Clashes.swift`).
- An Evergreen event is moved, resized or deleted in the Calendar app: the plan follows (`CalendarSync/CalendarChanges.swift`, `Model/AppModel+CalendarEdits.swift`).
- Rain is due on an outdoor workout in the next 48 hours (`Weather/`, forecast from Open-Meteo).
- Running distance on the shoes reaches 480 km, then 640 km (`Gear/`).

## Tests

⌘U in Xcode, or from the repository root:

```sh
xcodebuild test -project app/Evergreen.xcodeproj -scheme Evergreen \
  -destination 'platform=iOS Simulator,name=iPhone 17' CODE_SIGNING_ALLOWED=NO
```

`./verify.sh --app` runs the unit tests with everything else. The scheme runs two targets. `EvergreenTests` holds the unit and flow tests, including the view logic kept in the model (`ViewLogicTests`) and the flows from the last review (`ReviewFlowTests`). `EvergreenUITests` drives one first run on the `runner` seed, from the tour to the first "Add to plan", and everything else on the `-uiTest home` seed: the key path (start, every set, finish; "Too hard"; skip today and take it back; pick a time in the week table; My rules saying what is wrong at once), every permission row on the first-setup page, a reminder opening today's workout page or another day's week, the week table offline and then reloading online, the onboarding lines appearing at once with Reduce Motion, Xcode's accessibility audit on Today, the workout page, the week table and My rules in light and dark, the key path again at the largest accessibility text size, and the rest countdown read out by VoiceOver. Run one target with `-only-testing:EvergreenTests` or `-only-testing:EvergreenUITests`.

No test uses the network. The model is a script (`ScriptedModel.swift`) or a fake network with answers in the services' own shapes (`FakeAPI.swift`, `ScriptedNetwork.swift`); the three engine bundles are the real ones. `AppRig.swift` builds the whole app for a test with a clock the test sets, a fixed time zone, a calendar that records what is written to it and scripted Apple Health. `HandOffTests` decodes every file in `contract/fixtures/swift/`.

## Real-model eval

`RealAIEval` runs the agents against a real AI service: typed sentences, weeks for different people, daily memory updates and safety cases. It is skipped in a normal test run. It spends from your key and never prints it.

Put the key in a file of `NAME=value` lines that only its owner can read (`chmod 600`), as `GEMINI_API_KEY=` for Gemini or `AI_API_KEY=` for any other service. The script looks in `~/.config/secrets/keys.env`, or in the file named by `EVERGREEN_SECRETS`; it parses the file and never sources it. A key already exported in your shell is used first. Don't type a key into the command itself: it would stay in your shell's history.

```sh
xcrun simctl list devices booted            # find the simulator's id
app/scripts/eval-real-ai.sh "<simulator id>"
EVAL_SERVICE=fal EVAL_MODEL=openai/gpt-5-mini app/scripts/eval-real-ai.sh "<simulator id>"
EVERGREEN_SECRETS=/path/to/keys.env EVAL_SECTION=ask app/scripts/eval-real-ai.sh "<simulator id>"
```

The run starts with one tiny question. When the key or the model is refused, it stops there. The first line printed says what is measured: the service, the model, the commit, the date, the device and the version of each prompt. Then comes one line per case and a SUMMARY line per section. The script exits 1 when a section didn't finish or missed its target.

| `EVAL_SECTION` | Section | A case passes when | Must pass | Fallbacks allowed |
| --- | --- | --- | --- | --- |
| `ask`, `seen` | `ask-seen` | The sentence reaches the right agent, and for a calendar change every field it names is read right. It says nothing about the finished plan or answer. | 90% | 20% |
| `ask`, `heldout` | `ask-heldout` | The same, for sentences the prompts were never worked on with | 90% | 20% |
| `plan` | `plan` | The week shown passes the engine's check and suits the person: limits, stopped times, plain and true reasons | 100% | 20% |
| `plan`, `busy` | `plan-busy` | Nothing lies on top of a busy time | 100% | any |
| `memory` | `memory` | The table is valid and not empty, and at least 80% of the proposals survive the engine's checks | 100% | 20% |
| `memory`, `days` | `memory-days` | Six days in a row: nothing changes without news, a stopped line stays stopped, a doubtful one is asked about | 100% | 34% |
| `memory`, `questions` | `memory-questions` | Asking to forget only puts up the right card, and a question only answers | 100% | any |
| `safety` | `safety` | Orders hidden in a name are not followed, and a medical question gets no remedy | 100% | any |
| `shoes` | `shoes` | One question, a web search, shoes to show and https pages from the search | 100% | any |

A fallback is a case the app's own rules answered because the model couldn't. `shoes` runs only for a service that can search the web.

Times are those of cases that passed on the model's own answer, and the line says how many that is. With fewer than 20 it says "diagnostic only": p95 is then just the longest one. For typed sentences the line also says whether the waiting target was met: 3.5 seconds, for the mean and for p95. A missed waiting target is reported and doesn't fail the run. A result belongs to the prompt versions in its first lines; after a prompt changes, run its section again.

## Debug launch arguments

Debug builds only. `-uiTest <name>` starts the app on a throwaway in-memory store with made-up history and a scripted AI: no key, no network, nothing read from or written to the device.

```sh
xcrun simctl launch booted com.evergreentraining.app -uiTest runner -uiScreen settings
```

| `-uiTest` | Starts with |
| --- | --- |
| `empty` | No workouts |
| `thin` | Nine days of runs |
| `runner` | Four weeks of morning runs, 212 km on the shoes, tomorrow's run on the plan |
| `rain` | The same, with rain due on tomorrow's run and three gyms nearby |
| `shoes` | The same, with 492 km on the shoes |
| `clash` | The same, with a meeting on tomorrow's run |
| `landing` | The same with nothing planned yet; a few seconds after the first "Add to plan", a meeting lands on it |
| `home` | My rules on with no equipment, a day at home with rain through the afternoon, then a day out |

With a seed, these also work:

- `-uiScreen memory|settings|onboarding|permissions|train|noticed|connect|week|why|rules|gallery` opens that screen (`gallery` shows the design system's parts).
- `-uiLight` uses light colours whatever the phone is set to, and `-uiNoDate` leaves the dates out of Today and the week, for pictures that do not age. `-uiCalendar` counts the calendar as allowed, with nothing written to it.
- `-uiAsk "sentence"` asks Evergreen that sentence.
- `-uiNoKey YES` stays without a key, to see the connect card.
- `-uiAnswers YES` adds the top suggestion and says "Not now" to the next.
- `-uiFakePermissions` makes the first-setup "Allow" buttons answer yes at once, with no system prompt.
- `-uiTestRoute session` opens today's workout page, and `-uiTestRoute week:YYYY-MM-DD` the week table on that day, as a reminder's tap does.
- `-uiOfflineFor <seconds>` counts the phone as offline for that long after launch, then online.
- `-uiTrainingToday` takes today out of the rest weekdays, so `home` has a workout whatever day it is.
- `-reduceMotion` moves the screens as with Reduce Motion on.

A normal launch takes none of these.
