# Evergreen: your workouts keep their place in a real week

A planned workout rarely survives the week: a meeting lands on it, it rains, you stay in and skip it. Evergreen is an iPhone app that plans your training around the week you actually have, and helps you move it when the week changes.

<img src="docs/screenshots/today.png" width="30%" alt="Today: the next suggested workout and why, above a picture of the week">

▶ [Try it in your browser](https://tony-workbench.github.io/Evergreen/): a meeting lands on a run, and you decide · [Watch the film](https://tony-workbench.github.io/Evergreen/demo.mp4) (under two minutes, with sound, [what it shows when](docs/demo-script.md)) · [Run it in the simulator](#run-it)

It runs entirely on the phone, with no server:

- **The AI you choose**, with your own key (Gemini, FAL, OpenAI, Claude, OpenRouter, DeepSeek, Grok, Kimi, Qwen, GLM, MiniMax, or any https address with the same chat API; [which were measured](#limits)) plans the week, keeps the daily memory and answers what you type.
- **Apple Health** and **Calendar** are where your workouts, sleep and free time come from.
- **Open-Meteo** says when rain is due; **Apple Maps** finds indoor places nearby.

Evergreen grew out of [an earlier app our team built](https://github.com/jonathangoldsmith/Evergreen) in November 2026.

## What it does without being asked

- **A meeting lands on a workout.** It finds the nearest free time and asks once. The workout moves when you say yes, with Undo; "Keep it" leaves it for good.
- **Rain is due on a run.** It asks "Move, or go indoors?" with the dry time and up to three gyms nearby.
- **Your shoes reach 480 km.** It gives a heads-up; at 640 km it says what to look for in a new pair, with the pages it found. It never buys anything.
- **A day at home.** It reminds you until the session is done, never at night; a rainy afternoon gets two or three six-minute breaks instead.
- **Every night.** It turns the day's workouts and sleep into a short memory. "Not now" on a suggestion stops planning around that habit.

<p>
  <img src="docs/screenshots/why.png" width="24%" alt="Why this: the habit and the free time the suggestion is based on">
  <img src="docs/screenshots/ask.png" width="24%" alt="Ask: a typed request shown as a preview to confirm">
  <img src="docs/screenshots/home-week.png" width="24%" alt="The week as a table: each day at home, out or rest, its time and movements">
  <img src="docs/screenshots/home-workout.png" width="24%" alt="The workout page: a squat with a picture of the start and the end">
</p>

You can also ask in a sentence ("Find me 45 minutes to run tonight"), see and forget what it remembers, set your own rules (rest days, hours, equipment, movements to avoid), and train at home on a guided workout page that saves to Apple Health. Every rule and number is in [What it does, in full](docs/FEATURES.md).

## How it works

![Apple Health feeds the memory agent, whose short list of facts goes to the recommendation agent. It proposes a week; code checks it and sends it back with reasons, up to twice. What passes goes to the calendar agent, which finds the time around your calendar and the rain. Today shows it, and after your yes it is written to the Evergreen calendar.](docs/how-it-works.svg)

A model proposes; code checks and is the only thing that writes. Nothing goes on your calendar until you add it, and a workout with a meeting on it moves only after your yes. More in [How it works](docs/ARCHITECTURE.md), and [what happens when something fails](docs/tech-plans/0.1.0-real-week.md#architecture).

## What you need

- A Mac with Xcode (tested with Xcode 27.2) and an iPhone simulator. The app runs on iOS 18 or later.
- Only for the tests: Node.js 20 or newer and, for the live demo's check, [uv](https://docs.astral.sh/uv/) with a headless browser ([set up](LOCAL_DEV.md#set-up)).
- An API key for one AI service. Gemini is picked at first ([get a key](https://aistudio.google.com/apikey)); a [FAL key](https://fal.ai/dashboard/keys) reaches hundreds of models from Google, OpenAI, Anthropic, DeepSeek and others. You pay the service for what you use.

## Run it

1. Get the code: `git clone https://github.com/tony-workbench/Evergreen.git` and `cd Evergreen`.
2. Open `app/Evergreen.xcodeproj` in Xcode.
3. Choose an iPhone simulator at the top of the window and press Run.
4. Go through the short tour and allow Calendar, Health and Notifications. Saying no to any of them never blocks the app. Evergreen reads the iPhone's own calendar. To read Google Calendar too, [add a client id](app/README.md#google-calendar).
5. On "Connect your AI", pick the service and the model, paste your key and press "Check connection & save".
6. Today shows your first suggestions. Tap "Add to plan" on one, or tap a dashed block in the week.

A simulator has no workouts in Apple Health, so the app starts with two general suggestions. To see it with a month of made-up runs instead:

```sh
xcrun simctl launch booted com.evergreentraining.app -uiTest runner
```

Something doesn't build, sign or show up? [When something goes wrong](LOCAL_DEV.md#when-something-goes-wrong). To put it on your own iPhone, see [the two routes](LOCAL_DEV.md#on-a-real-iphone).

## Test it

```sh
npm ci --ignore-scripts   # once: the lint, format and type tools
uv run --locked scripts/demo/check.py install chromium   # once: the browser for the live demo's check
./verify.sh               # everything that needs no simulator, and no key
./verify.sh --app         # also builds the app and runs its unit tests
```

`./verify.sh` also plans 30 made-up weeks at home (`npm run eval:home` in `recommend-agent/`, no AI call) and runs the same rule checks the app runs on every week the AI plans: rest days, the time you have, your equipment, movements you avoid. 30 of 30 test weeks pass every check. The table compares the planner before its latest fixes with the planner now:

| In 67 sessions at home | Before | Now |
| --- | --- | --- |
| Runs past the time you have | 41 of 67 | 0 of 67 |
| Has fewer than four movements | 25 of 67 | 0 of 67 |

`./verify.sh` fails if these numbers no longer match the eval. What it checks, and the other tests, are in [Local development](LOCAL_DEV.md#commands).

## What leaves your phone

- To the one AI service you chose, with your key: what you type, a short table of facts about your training (counts, times, averages), the hours you are free and whether each day is at home, out or rest and, with My rules on, your limits and the movements open to you. When your shoes are worn, their name and distance, and the service searches the web for a new pair. Never raw health readings, names, calendar event titles or places.
- To Google, if you connect Google Calendar: your sign-in, on Google's own page, and requests for your calendars' names and for when and where your events are, whether they count as busy and whether you accepted them. It asks Google for two read-only permissions, the list of calendars and their events. Google's page speaks of events as a whole; Evergreen never asks for their titles, and can't change anything.
- To Apple's geocoder, with a home set in My rules: the typed place of an event without a map location, once.
- To Open-Meteo, with rain check on: your location rounded to about a kilometre.
- To Apple Maps, when rain is due on an outdoor workout: the same rounded location and the word "gym".
- To openrouter.ai, if you choose FAL: a request for its public list of models, without your key.

Nothing else. What is kept on the phone, for how long, and how to delete it: [Privacy](docs/PRIVACY.md).

## Limits

- It needs about two weeks of workouts in Apple Health to learn your routine.
- Without a key it suggests nothing new: Today and Ask ask you to connect one, while your plan, calendar and memory keep working. When the AI can't be reached, typed requests fall back to simple word matching.
- Some models understand you better than others. Of 43 typed requests through FAL, Gemini 4 Hydrogen read 42 right with the present [prompts](PROMPTS.md#last-results). With the ones before, it read 43, GPT-5 mini and Claude Haiku 4.5 read 41, and DeepSeek Chat read 39. That counts whether the request was understood, not how good the plan or answer was. Run it again with [the real-model eval](app/README.md#real-model-eval).
- Those four, through FAL, are the only ones tried with a real key. The other services use the same two APIs and may need a fix.
- Every week a model plans is checked by code before you see it, but Evergreen can't see your form or know an injury. It is not medical advice.
- Change or delete an Evergreen workout in the Calendar app, or in a calendar that syncs with your iPhone's, and your plan follows. That happens the next time Evergreen runs and your iPhone has the change; a deletion takes up to a couple of minutes to be sure of.

## Films

Two short stories around Evergreen, made with generated pictures and video. Click a picture to play the film.

| "It finds the time" (63 seconds, with music) | "Don't give it back" (30 seconds, with sound) |
| --- | --- |
| <a href="https://tony-workbench.github.io/Evergreen/films/it-finds-the-time.mp4"><img src="docs/films/it-finds-the-time.jpg" width="380" alt="She runs out of the open door behind the tree"></a> | <a href="https://tony-workbench.github.io/Evergreen/films/dont-give-it-back.mp4"><img src="docs/films/dont-give-it-back.jpg" width="380" alt="In the old mirror she holds a flame; her mother watches from across the table"></a> |
| She falls asleep over her laptop. A small felt tree climbs out of her phone, shuts it, and gets her out for a run. | Around 1636, a young woman sees herself in a mirror doing what she can't do yet. She gives the mirror away and practises until dawn. |

## More

**Using it:** [What it does, in full](docs/FEATURES.md) · [Privacy](docs/PRIVACY.md) · [What changed](CHANGELOG.md)

**How it is made:** [How it works](docs/ARCHITECTURE.md) · [How the agents connect](contract/AGENTS.md) · [What the agents can do](docs/AGENT-CAPABILITIES.md) · [Prompts](PROMPTS.md) · [The design](docs/design/DESIGN.md) · [Decisions](docs/adr/README.md) · [The app's code](app/README.md) · [The week at home](recommend-agent/docs/HOME.md) · [Glossary](GLOSSARY.md)

**Working on it:** [Local development](LOCAL_DEV.md) · [How changes are made](CONTRIBUTING.md) (issues are welcome) · [For coding agents](AGENTS.md) · [Requirements](docs/PRD.md) · [Tech plans](docs/tech-plans/README.md) · [What 0.1.0 is built from](docs/implementation/0.1.0-real-week/IMPLEMENTATION.md) · [Acceptance](docs/ACCEPTANCE.md) · [Screen checks](docs/design-qa.md) · [Incidents](docs/INCIDENTS.md) · [Release](RELEASE.md)

PolyForm Strict 1.0.0 ([LICENSE](LICENSE)), except the files listed in [NOTICE](NOTICE). You may read it and run it for noncommercial purposes; you may not distribute it, change it or build new works on it.
