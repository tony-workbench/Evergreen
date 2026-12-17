# Evergreen: your workouts keep their place in a real week

A planned workout rarely survives the week: a meeting lands on it, it rains, you stay in and skip it. Evergreen is an iPhone app that plans your training around the week you actually have, and moves it when the week changes.

<img src="docs/screenshots/today.png" width="30%" alt="Today: the next suggested workout and why, above a picture of the week">

**30 of 30 test weeks pass every rule check** (rest days, the time you have, your equipment, movements you avoid, rain), the same checks code runs on each week the AI plans before you see it.

▶ [Watch the two-minute walkthrough](docs/demo.mp4) · [Start here: 1, 5 or 15 minutes](START_HERE.md) · [Run it in the simulator](#run-it)

- **The AI you choose**, with your own key (Gemini, FAL, OpenAI, Claude, OpenRouter, DeepSeek, Grok, Kimi, Qwen, GLM, MiniMax, or any https address with the same chat API) plans the week, keeps the daily memory and answers what you type.
- **Apple Health** and **Calendar** are where your workouts, sleep and free time come from.
- **Open-Meteo** says when rain is due; **Apple Maps** finds indoor places nearby.
- **Screen Time** unlocks the apps you choose once you have trained.

This continues [the app our team built](https://github.com/jonathangoldsmith/Evergreen) in November 2026. It now runs entirely on the phone, with no server.

## What it does without a tap

- **A meeting lands on a workout.** It moves the workout to the nearest free time, says so once, and offers Undo.
- **Rain is due on a run.** It asks "Move, or go indoors?" with the dry time and up to three gyms nearby.
- **Your shoes reach 480 km.** It says what to look for, with the pages it found. It never buys anything.
- **A day at home.** It reminds you until the session is done, never at night; a rainy afternoon gets two or three six-minute breaks instead.
- **Every night.** It turns the day's workouts and sleep into a short memory. "Not now" on a suggestion stops planning around that habit.

<p>
  <img src="docs/screenshots/why.png" width="24%" alt="Why this: the habit the suggestion is based on">
  <img src="docs/screenshots/ask.png" width="24%" alt="Ask: a typed request shown as a preview to confirm">
  <img src="docs/screenshots/home-week.png" width="24%" alt="The week as a table: each day at home, out or rest, its time and movements">
  <img src="docs/screenshots/home-workout.png" width="24%" alt="The workout page: a squat with a picture of the start and the end">
</p>

You can also ask in a sentence ("Find me 45 minutes to run tonight"), see and forget what it remembers, set your own rules (rest days, hours, equipment, movements to avoid), train at home on a guided workout page that saves to Apple Health, and earn screen time by working out. Every rule and number is in [What it does, in full](docs/FEATURES.md).

## How it works

```mermaid
flowchart LR
  H[Apple Health] --> M[Memory agent]
  M --> R[Recommendation agent]
  R -- proposed week --> K{Code checks}
  K -- passes --> C[Calendar agent]
  K -- fails: fix, up to twice --> R
  Cal[Your calendar] --> C
  Rain[Open-Meteo] --> C
  C --> T[Today]
  G((Your AI, your key)) -.-> M & R & C
```

A model proposes; code checks and is the only thing that writes. Nothing goes on your calendar until you add it, except moving an added workout out of a meeting's way. More in [How it works](docs/ARCHITECTURE.md).

## Proof

From `npm run eval:home` in `recommend-agent/` (30 made-up weeks, 67 sessions at home, no AI call), comparing the engine before its latest planning fixes with the engine now:

| In 67 sessions at home | Before | Now |
| --- | --- | --- |
| Runs past the time you have | 41 of 67 | 0 of 67 |
| Has fewer than four movements | 25 of 67 | 0 of 67 |

`./verify.sh` runs this eval and fails if these numbers no longer match it.

## What you need

- A Mac with Xcode (tested with Xcode 27.2) and an iPhone simulator. The app runs on iOS 18 or later.
- Node.js 20 or newer, only for `./verify.sh` and the engines' tests.
- An API key for one AI service. Gemini is picked at first ([get a key](https://aistudio.google.com/apikey)); a [FAL key](https://fal.ai/dashboard/keys) reaches hundreds of models from Google, OpenAI, Anthropic, DeepSeek and others. You pay the service for what you use.
- For earned screen time, an iPhone: Screen Time locks run only on a device. See [the app's README](app/README.md#run-it) for signing.

## Run it

1. Get the code: `git clone https://github.com/tony-workbench/Evergreen.git` and `cd Evergreen`.
2. Open `app/Evergreen.xcodeproj` in Xcode.
3. Choose an iPhone simulator at the top of the window and press Run.
4. Go through the short tour and allow Calendar, Health, Notifications and Screen Time. Saying no to any of them never blocks the app. Evergreen reads the iPhone's own calendar, and your Google Calendar once you press Connect. Connect shows in a build with a Google client id: [how to add one](app/README.md#google-calendar).
5. On "Connect your AI", pick the service and the model, paste your key and press "Check connection & save".
6. Today shows your first suggestions. Tap "Add to plan" on one, or tap a dashed block in the week.

A simulator has no workouts in Apple Health, so the app starts with two general suggestions. To see it with a month of made-up runs instead:

```sh
xcrun simctl launch booted com.evergreentraining.app -uiTest runner
```

## Test it

```sh
./verify.sh          # engines, contract, eval, README numbers, secret scan; no key
./verify.sh --app    # also builds the app and runs its unit tests in the simulator
```

The UI tests and the eval against the real model are in [the app's README](app/README.md#tests).

## What leaves your phone

- To the one AI service you chose, with your key: what you type, a short table of facts about your training (counts, times, averages) and, with My rules on, your limits and the movements open to you. Never raw health readings, names, calendar event titles or places.
- To Google, if you connect Google Calendar: your sign-in, on Google's own page, and requests for your calendars' names and for when and where your events are. Their titles are never asked for, and nothing is changed in your calendar.
- To Apple's geocoder, with a home set in My rules: the typed place of an event without a map location, once.
- To Open-Meteo, with rain check on: your location rounded to about a kilometre.
- To Apple Maps, when rain is due on an outdoor workout: the same rounded location and the word "gym".
- To openrouter.ai, if you choose FAL: a request for its public list of models, without your key.

Nothing else. There is no Evergreen server.

## Limits

- It needs about two weeks of workouts in Apple Health to learn your routine.
- Without a key it suggests nothing new: Today and Ask ask you to connect one, while your plan, calendar and memory keep working. When the AI can't be reached, typed requests fall back to simple word matching.
- Some models understand you better than others. On 43 typed requests through FAL, Gemini 4 Hydrogen got 43 right, GPT-5 mini and Claude Haiku 4.5 got 41, and DeepSeek Chat got 39. Every week a model plans is checked by code before you see it.
- The walkthrough was recorded in the simulator with sample data.

## Films

[!["It finds the time": she runs out of the open door behind the tree](marketing/final/poster.jpg)](marketing/final/it-finds-the-time.mp4)

["It finds the time"](marketing/final/it-finds-the-time.mp4) (63 seconds) and ["Don't give it back"](marketing/dont-give-it-back/final/dont-give-it-back.mp4) (30 seconds). How they were made: [marketing](marketing/README.md).

## More

[What it does, in full](docs/FEATURES.md) · [How it works](docs/ARCHITECTURE.md) · [How the agents connect](contract/AGENTS.md) · [The design](DESIGN.md) · [The app's code](app/README.md) · [The week at home](recommend-agent/docs/HOME.md) · [What changed](CHANGELOG.md)

MIT licence, except the files listed in [NOTICE](NOTICE).
