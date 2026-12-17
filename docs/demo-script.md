# The walkthrough film

What [`docs/demo.mp4`](demo.mp4) says and shows. It is 1 minute 39 seconds long, wide, with a voice, captions on a bar under the picture, and chapters. Every phone picture is version 0.1.0 on a real iPhone, on made-up people and calendars. To try the same things yourself, open [the live demo](https://tony-workbench.github.io/Evergreen/).

## The thread

1. **The need:** Maya runs at seven, and work puts a meeting on it.
2. **What the app does about it,** the longest part: it suggests the run and says why, she adds it, the meeting lands, one yes moves the run, and Undo puts it back.
3. **The same idea elsewhere,** once each: rain, a typed sentence, a day at home, and what it remembers.
4. **One number,** the one in the [README](../README.md#test-it), and where to try it.

## Scene by scene

The words on the bar are the words of the voice.

| From | Chapter | Words | On screen |
| --- | --- | --- | --- |
| 0:00 | A meeting takes the run’s time | Maya runs at 7. | A card: one morning as a line, with the run on it |
| 0:02 |  | Then work puts a meeting on it. | The meeting drops on the run |
| 0:05 |  | Evergreen finds the run a new time. | The run slides to the free time after it |
| 0:10 | The next run, and why | It knows her routine, and suggests the next run. | Today: "Run, Thursday at 7 AM." |
| 0:15 |  | Ask why, and it tells you. | Why opens |
| 0:18 |  | She usually runs then, and the morning is free. | The habit from Apple Health, and the free time from the calendar |
| 0:22 |  | One tap, and it’s on the plan. | Add to plan, then "Added" |
| 0:27 | The meeting lands, and the run moves | Then the meeting lands. | "A meeting lands on your run tomorrow. Move it to 7:45 AM?" |
| 0:29 |  | It has already found the next free time. | Its answers: Move, Keep it, Pick another time |
| 0:33 |  | Say yes, and the run moves to 7:45. | Move, then "Saved your workout" |
| 0:39 |  | The rest of her week stays as it was. | The week, with one run moved |
| 0:42 |  | Changed your mind? Undo. | Undo; Thursday is at 7:00 again |
| 0:46 | Rain | Rain tomorrow? It finds a dry hour. | "Rain at 7 tomorrow. Move to 1 PM, or go indoors?", then Move |
| 0:51 |  | Or a gym nearby. | Indoors, with three gyms |
| 0:54 | Ask in a sentence | Or just ask. | "Find me 45 minutes to run tonight" is typed |
| 0:59 |  | Nothing changes until you confirm. | The preview, Confirm, and the run on the week |
| 1:04 | A day at home | At home, it takes you through the workout. | Start today's workout; Squat, set 1 of 3 |
| 1:10 |  | One set at a time. It even counts your rest. | Done with this set, then the rest counts down |
| 1:15 | What it remembers | See what it remembers. | What I remember |
| 1:17 |  | Tap a day, and it stops planning around it. | Sunday is tapped off |
| 1:22 |  | Or tell it to forget everything. | "Forget everything I remember?", then Forget |
| 1:26 | Thirty test weeks | We gave it 30 test weeks. | Thirty weeks are ticked off |
| 1:28 |  | Every plan passed every check. | "30 of 30 test weeks pass every check" |
| 1:33 | Try it | Try it yourself, in your browser. | The address of the live demo and of the repository |

## What it doesn't show

Google Calendar, choosing an AI service, the shoes, the reminders at home, and My rules. They are all in [What it does, in full](FEATURES.md).

## Making it again

The words, the takes and the camera are in [`scripts/walkthrough/film.py`](../scripts/walkthrough/film.py). Change them there and in the table above.

1. **Film the takes** on a paired, unlocked iPhone with Do Not Disturb on: `TEAM=<team id> BUNDLE=<your own bundle id> scripts/walkthrough/record.sh <iPhone UDID> <work folder>`. It installs a copy under your own bundle id, so an Evergreen already on the phone is not touched. Each take is a UI test in [`WalkthroughTakes.swift`](../app/EvergreenUITests/WalkthroughTakes.swift), on a seeded launch.
2. **Look at every take.** Throw one away if a notification shows in it. The renderer paints over the status bar, with its clock; it can't know a notification.
3. **Render:** `ELEVENLABS_API_KEY=... uv run --locked scripts/walkthrough/render.py <work folder> docs/demo.mp4`. A sentence already spoken is not asked for again.
4. **Check:** play it once from start to end, put its fingerprint in `scripts/media.sha256`, and run `scripts/verify-media.sh`.

The voice is ElevenLabs' stock voice Chris, with model Eleven v4 and its default settings. The music, `scripts/walkthrough/music.mp3`, was made with ElevenLabs Music for the short film "It finds the time".
