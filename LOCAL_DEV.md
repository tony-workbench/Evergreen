# Local development

From a clean Mac to your first change. When this page and the code disagree, the code is right; please fix the page.

## Set up

1. Install Xcode (from the App Store, with an iOS simulator) and Node.js 20 or newer; `.nvmrc` names the version used here. The live demo's check, the walkthrough's scripts and `ruff` run through [uv](https://docs.astral.sh/uv/).
2. Get the code and its check tools:

   ```sh
   git clone https://github.com/tony-workbench/Evergreen.git
   cd Evergreen
   npm ci --ignore-scripts                 # ESLint, Prettier and TypeScript for the checks
   git config core.hooksPath .githooks     # checks commit messages
   uv run --locked scripts/demo/check.py install chromium   # the browser the live demo is checked in
   ```

3. Run `./verify.sh`. It needs no key and calls no AI; without uv or that browser it leaves their parts out and says so. The first run installs each engine's one build tool.
4. Open `app/Evergreen.xcodeproj`, choose an iPhone simulator and press Run.

To see the app with a month of made-up runs, no key needed:

```sh
xcrun simctl launch booted com.evergreentraining.app -uiTest runner
```

## Where things are

| Folder | What | Read |
| --- | --- | --- |
| `app/` | The iPhone app | [app/README.md](app/README.md) |
| `memory-agent/` | Facts and memory | [README](memory-agent/README.md) |
| `recommend-agent/` | The week, its checks, workouts at home | [README](recommend-agent/README.md) |
| `calendar-planner/` | Finds times around events | [README](calendar-planner/README.md) |
| `contract/` | The shapes they share, tested together | [AGENTS.md](contract/AGENTS.md) |
| `docs/` | Product, plans, privacy, design | [README, "More"](README.md#more) |

The three engines are JavaScript. Each is built into one file in its `dist/`, a copy of which ships in `app/Evergreen/Resources/` and runs in JavaScriptCore on the phone. After changing one:

```sh
cd recommend-agent                         # or memory-agent, calendar-planner
npm ci --ignore-scripts && npm test && npm run build
cp dist/recommend-phone.js ../app/Evergreen/Resources/Engines/
```

(`memory-phone.js` goes to `Resources/Memory/`, `calendar-phone.js` to `Resources/Engines/`.)

**A first change to try:** in `app/Evergreen/Model/Automatic.swift`, change a switch's hint, run the app with `-uiTest runner -uiScreen settings`, and see it on the screen. Then undo it.

## Commands

| Command | What it does |
| --- | --- |
| `./verify.sh` | Everything that needs no simulator: engines, contract, bundle copies, home-week eval, README numbers, lint, format, types, the live demo in a headless browser, secret scan. Says that the app was not checked |
| `./verify.sh --app` | The same, then builds the app and runs its unit tests. `SIMULATOR='iPhone 17e' ./verify.sh --app` picks another simulator |
| `./verify.sh --app-only` | Just the app: Swift format, Debug build and unit tests, then a Release build checked for debug code and keys |
| `npm run -s lint`, `format:check`, `types` | ESLint, Prettier and TypeScript over the engines and the contract; `npm run format` rewrites the layout |
| `xcrun swift-format format -i -r app` | The Swift layout, with the settings in `.swift-format` |
| `uv run --locked scripts/lint-python.py` | Lint and layout of the Python scripts, with the settings in `ruff.toml`; `--fix` repairs what it can |
| `uv run --locked scripts/demo/check.py` | Goes through the live demo (`docs/demo/`) at four window sizes, two of them also with wide letters, in a headless browser |
| `python3 -m http.server --directory docs` | The live demo on this Mac, at `http://localhost:8000` |
| `node scripts/demo/record-answers.mjs` | Asks Claude the demo's example sentences again, with the app's prompts, and rewrites `docs/demo/answers.mjs`. **It spends from your key** (`ANTHROPIC_API_KEY`) |
| `scripts/walkthrough/record.sh`, then `render.py` | Films the app on a paired iPhone and makes `docs/demo.mp4`. [How](docs/demo-script.md#making-it-again) |
| `scripts/verify-media.sh` | Plays the walkthrough and the two short films through, and compares each file with `scripts/media.sha256` |
| `npm test` in an engine or `contract/` | That part's tests alone |
| `npm run eval:home` in `recommend-agent/` | The 30 made-up weeks behind the README's table |
| `scripts/app-log.sh` | The last two minutes of the app's log from the booted simulator |
| `TEST_RUNNER_REAL_CALENDAR=1 xcodebuild test ... -only-testing:EvergreenTests/RealCalendarTests` | The writer on the iPhone's real calendar, on a calendar of its own that it removes again. Allow calendar access when asked |
| `app/scripts/eval-real-ai.sh "<simulator id>"` | The agents against a real AI. **It spends from your key.** [How](app/README.md#real-model-eval) |

App tests one by one, the UI tests and the launch arguments are in [app/README.md](app/README.md#tests). CI runs the same checks on every push, and builds and unit-tests the app on a Mac.

Settings the scripts read: `SIMULATOR`; `EVERGREEN_STRICT=1` (a missing bundle fails instead of being skipped); `EVERGREEN_CONTRACT` and `EVERGREEN_MEMORY_BUNDLE`, `EVERGREEN_RECOMMEND_BUNDLE`, `EVERGREEN_CALENDAR_BUNDLE` (another copy to test against); `EVERGREEN_SECRETS` (the file with your AI key, for the real-model eval only). No port is used and no server is started. The Google client id goes in `app/Local.xcconfig` ([how](app/README.md#google-calendar)).

## On a real iPhone

| Route | What you need | What to know |
| --- | --- | --- |
| Your own build | A Mac with Xcode and a free Apple account | Under Signing & Capabilities choose your personal team and change the bundle identifiers to your own. Apple's signature from a free account ends after 7 days: the app stops opening until you run it from Xcode again. Installing over the old copy keeps its data |
| TestFlight | An invite from someone with a paid Apple developer account | Not offered today |

A simulator can't show real Health data, real notifications in the background or the lock screen. [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) marks what needs a phone.

## The first run again

- **To see the pages only:** launch with `-uiTest empty -uiScreen onboarding`. Nothing is saved.
- **The real thing, simulator:** `xcrun simctl uninstall booted com.evergreentraining.app`, then `xcrun simctl privacy booted reset all com.evergreentraining.app`, then Run.
- **On an iPhone:** delete the app and install it again. iOS keeps an app's Keychain when it is deleted; the first launch of the new install clears what was left there, the AI key and the Google sign-in included. The Evergreen calendar and the workouts saved in Apple Health stay: delete those in the Calendar and Health apps.

"Forget everything" is not a reset: it deletes what was learned and keeps your settings, key and coming workouts.

## Reading the log

`scripts/app-log.sh` prints the last two minutes from the simulator. In Xcode's console, or in Console on the Mac with the iPhone connected, filter by the subsystem `com.evergreentraining.app`. The categories are `model`, `agent`, `calendar`, `health`, `workout`, `content`, `notifications` and `triggers`. Lines say what failed and its code, never what you typed, a key or an event. To time a question from sending to answer, record the app in Instruments with os_signpost; the interval is called "Ask".

## When something goes wrong

| What you see | Why, and what to do |
| --- | --- |
| `./verify.sh` says Node.js 20 or newer is needed | Install it, or `nvm use` |
| `copy dist over: ...` | An engine was built but its copy in the app is old. Copy it as above |
| A test in `recommend-agent` says the committed bundle isn't the current build | Run `npm run build` there and commit `dist/` |
| `README.md lacks: ...` | The eval's numbers changed. If you meant that, update the README's table to the numbers printed |
| `Unable to find a device` | No simulator of that name: `xcrun simctl list devices available`, then set `SIMULATOR` |
| The app won't sign for a phone | Choose your team and your own bundle identifiers |
| The app stopped opening on the phone after a week | The free signature ended. Run it from Xcode again |
| Only two general suggestions | Apple Health is empty, as in a new simulator, or reading it wasn't allowed. Health never says which. Try `-uiTest runner`, or iPhone Settings, Privacy & Security, Health |
| No suggestions, "Connect your AI" | No key is saved. A key is needed to plan; the plan, calendar and memory work without |
| "didn't accept that key" or "has hit its limit" | The service refused it: check the key and the credit on its page |
| The key is gone after each run in a simulator | It isn't: an unsigned simulator build keeps it sealed in a file, which goes when the app is uninstalled |
| No "Connect Google Calendar" | The build has no client id. [Add one](app/README.md#google-calendar) |
| Google asks to sign in again after 7 days | Your Google project is in Testing. Same page |
| A calendar change doesn't show in a background test | iOS decides when a background refresh runs. Bring the app forward to check at once |
