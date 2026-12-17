# What the agents can do

The whole of it: what isn't here, the app's agents can't do. Read from the code on 2026-12-21, version 0.1.0 (2).

## 1. Registered tools

| Agent | Tools | What they return or do |
| --- | --- | --- |
| Router | None | Names one agent for a sentence |
| Calendar agent | None | One change as an intent; the calendar engine turns it into a preview |
| Week planner | None | Sessions, checked by the recommendation engine |
| Movement chooser | None | Movements out of the list it was given |
| Plan questions (`PlanTalk`) | `suggested_week`, `workout_movements`, `remembered`, `week_limits`, `shoes` | Read only |
| Memory questions (`MemoryAgent`) | `memory_brief` | Reads what is remembered |
| | `stop_memory`, `restore_memory`, `forget_day`, `forget_everything` | Put a card on Today. Only the person's tap does it |
| Shoe search | The AI service's own web search | One question for each worn pair |
| Daily memory | None | Proposals, applied by the memory engine |

There are no tool servers, no tools loaded later, and no agent that starts another. `Orchestrator` calls each one.

## 2. What goes in, is made, and comes out

| Wanted | How | Limit |
| --- | --- | --- |
| A typed sentence | Ask | 2,000 characters; no voice, picture or file |
| Training history | Apple Health | 60 days of workouts, 28 of sleep and heart rate |
| Busy times | iPhone calendars, Google Calendar | Times, places and marks; never titles |
| A profile made elsewhere | A file, imported once in My rules | Refused whole if one value can't be used |
| A workout in the calendar | The Evergreen calendar | After the person's yes |
| A finished workout | Apple Health | Start and end of a strength workout |
| An answer | Text on Today | Not kept as a chat |
| A file, picture or message to someone | Not possible | |

There is no export.

## 3. Public search

One use: replacement shoes, when a pair is worn. Only Gemini, FAL and OpenRouter can search; with others the advice is general. The search runs at the service, without the person's accounts or this phone's browser. At most four lines are shown, with https links the search returned. The app doesn't open or check those pages. Nothing else is looked up on the web, health questions included.

## 4. Packaged skills

None are loaded. The agents' fixed instructions are the eight prompts in [PROMPTS.md](../PROMPTS.md), and their rules are the three engines that ship in the app.

## 5. Connections

| Service | Can | Can't |
| --- | --- | --- |
| iPhone calendar | Read busy times and places; create, move and delete its own events | Touch any other event |
| Apple Health | Read workouts, sleep, heart rate; save a strength workout | Change or delete anything there |
| Google Calendar | Read which calendars there are and when events are | Write |
| Open-Meteo | Hourly chance of rain | |
| Apple Maps | Three gyms nearby, a typed place's position | Book anything |
| The chosen AI service | Answer the requests above | Reach the phone |

## 6. Scheduled work

| What | When | Switch in Settings |
| --- | --- | --- |
| Remember yesterday | Once a day, at the first check | Daily memory update |
| Plan the week | First open of the day, a calendar change, Sunday evening | Weekly suggestions |
| Rain | Open, calendar change, refresh | Rain check |
| Shoes | The same | Shoe mileage check |
| Meetings on a workout | The same | Ask me when a meeting lands on a workout |
| Home reminders, and moving to the next time | At the day's times | Keep reminding me until I've trained |

A person can't set up a scheduled task of their own. iOS decides when a background refresh runs: never sooner than two hours, sometimes not for a day, and with the phone locked it does less.

## 7. Memory and acting alone

- Memory holds facts from Apple Health, the shoes and what the person confirmed. Never what was only suggested, and no advice.
- At most 25 lines and 200 words are used for planning. A line without new evidence for 35 days stops counting.
- Conversations aren't remembered: each question starts fresh, with the plan and memory as they are.
- Alone, by code and with a switch: ask about a meeting on a workout; move a home session to the day's next time; send at most six notifications a day.
- As the person's own choice, without asking again: a time, a length or a deletion on the Evergreen calendar goes into the plan.
- Never alone: move a workout off a meeting or out of the rain, add, cancel, stop, restore, forget, buy, or change a setting.

## 8. What it needs, and what we know

- iOS 18, an iPhone, and one AI key with credit. Each permission is optional and takes its part with it ([Privacy](PRIVACY.md#permissions)). Google needs a build with a client id.
- Reading a sentence was measured on four models through FAL with earlier prompts; planning, memory and safety have pass marks and no published result. Other services follow the same API and are still to be tried with a real key.
- The app's tests use a scripted model. They show what code does with an answer, not how good a model's answer is.
- This page is read from the code. What a real iPhone does with it is listed as pending in [Acceptance](ACCEPTANCE.md).
