# Product requirements

Version 0.1.0. Written down on 2026-12-21 from the app as it is, so that a change has something to be compared with. How it behaves in detail is in [What it does, in full](FEATURES.md); what counts as working is in [Acceptance](ACCEPTANCE.md).

## Executive summary

Evergreen is an iPhone app that plans a person's workouts around the week they really have, and moves them when the week changes. It learns from Apple Health and the calendar, proposes, says why, and writes only what the person accepted. It runs on the phone with the person's own AI key. The first version is for one person with an iPhone who trains, or wants to, and whose days don't hold still.

## Why, and what we expect

A plan is made on a good day and broken by an ordinary one: a meeting, rain, a day that ran late. Fixing it is small work that nobody does, so the session is dropped.

**Expected gain:** fewer planned workouts dropped because the day changed, and no time spent moving them. This is an expectation. The app sends nothing home, so it can only be seen by asking the people who use it.

## Background evidence

- What we have: how six health products compare a person with their own past ([research](../memory-agent/docs/RESEARCH.md)); thirty made-up weeks at home in which the first planner ran past the person's time in 41 of 67 sessions; our own use of the earlier team app in November 2026.
- What we don't have: interviews with people outside the team. No number about users is claimed anywhere for that reason. Five short talks with people who train around meetings come before the next large feature.

## What exactly is built

An iPhone app (iOS 18 or later) with a tour and setup, Today, Ask, This week, a workout page, What I remember, and Settings with My rules; three engines on the phone; one calendar called Evergreen. Nothing else: no server, web page, watch app or widget.

## Not goals

- No medical advice, diagnosis or rehabilitation. Pain gets "see a professional".
- No coaching to a target weight, calorie counting or food.
- Nothing is bought. Shoes get advice and links.
- No social feed, sharing or ranking.
- No events are changed except the ones Evergreen made.
- No sync between devices, no Android.

## Who, and use cases

As someone with a crowded calendar I want:

1. my usual run back in a free slot, so that I don't have to look for one;
2. to be asked once, with a free time ready, when a meeting lands on a workout;
3. to be asked, not told, when it will rain;
4. to say "find me 45 minutes tonight" and check the answer before it is written;
5. a session for a day at home that fits my time, my equipment and what I can do;
6. to see everything the app believes about me, and to delete any of it.

## Features, priority and acceptance

P0: without it the app has no point. P1: part of what it promises. P2: pleasant.

Every feature is accepted when its rows in [Acceptance](ACCEPTANCE.md) pass, the product owner has gone through it, **and** it was run on a real iPhone. The last two are still to be done for this version.

| Feature | Priority | Acceptance |
| --- | --- | --- |
| Plan a week with reasons; add, skip, undo | P0 | [Plan a week](ACCEPTANCE.md#1-plan-a-week) |
| Read busy times, write the Evergreen calendar | P0 | [Calendars](ACCEPTANCE.md#6-calendars) |
| Ask to move an added workout off a new meeting; follow what is changed in the Calendar app | P0 | [Changes by itself](ACCEPTANCE.md#5-changes-by-itself) |
| Memory that can be seen, stopped, forgotten | P0 | [Memory](ACCEPTANCE.md#3-memory-and-forgetting) |
| Ask in a sentence, with a preview | P1 | [Ask](ACCEPTANCE.md#2-ask) |
| My rules and workouts at home | P1 | [A workout day](ACCEPTANCE.md#4-a-workout-day) |
| Rain check | P1 | [Changes by itself](ACCEPTANCE.md#5-changes-by-itself) |
| Reminders until it's done | P1 | [A workout day](ACCEPTANCE.md#4-a-workout-day) |
| Google Calendar, read only | P1 | [Calendars](ACCEPTANCE.md#6-calendars) |
| Choice of AI service and model | P1 | [Ask](ACCEPTANCE.md#2-ask) |
| Short breaks on a rainy day; shoes | P2 | [Changes by itself](ACCEPTANCE.md#5-changes-by-itself) |

## Eligibility

| What is shown | To whom |
| --- | --- |
| Suggestions | Anyone with an AI key. With under two weeks of history they are general ones |
| Suggestions from habits | The same activity, weekday and hour in at least 3 of the last 4 weeks |
| Home sessions | My rules are on and the day is at home |
| Rain card | Rain check on, location allowed, an outdoor workout in the next 48 hours |
| Rainy-day breaks | A day at home with rain through the afternoon and room in the calendar |
| Shoe card | The person gave a start date for the shoes and they reached 480 km |

## Timing

| What | When |
| --- | --- |
| Memory | Once a day, for the day that ended |
| Week at home | First open of the day, a calendar change, Sunday evening |
| Meetings, rain, shoes | App opened, calendar changed, background refresh (no sooner than two hours; iOS decides) |
| Reminders | The evening before, 10 minutes before, at the time, at each later time. At most six notifications a day, none from 22:00 to 09:00 or the person's own earlier start |

## Layout

Today has one large thing first: the next workout as a scene, a rain question, or a shoe card. Under it, the week as a picture, then Ask. A preview or a question to confirm replaces what it is about; there is never more than one. The rules for looks and words are in the [design guide](design/DESIGN.md).

## Exit rules

- "Not now" takes a suggestion away and stops the habit behind it, with Undo.
- A rain card that was put away doesn't come back for that workout. A shoe card can be put off until the next launch.
- Reminders end when the session is done, skipped, or the day is marked out.
- A workout kept beside a meeting, or moved back beside it with Undo, isn't asked about again until the meeting or the workout has another time.
- A workout deleted in the Calendar app leaves the plan, with "Put it back".
- Any automatic check has a switch in Settings.
- Leaving a workout halfway keeps it for that day only.

## Counter-examples

- "Don't cancel my run" cancels nothing.
- A calendar that can't be read is not a free day.
- A strong week isn't a reason to add load past the limit.
- A meeting that touches a workout's end without covering it is no clash.
- An event that is missing once, or a calendar that couldn't be read, is not a deletion.
- "Forget Tuesday" never forgets everything.

## Interaction rules

| The person | The app | It never |
| --- | --- | --- |
| Taps "Add to plan" | Adds it at once if nothing else has to move, otherwise shows a preview | Adds a time that has passed |
| Taps twice | Adds once | Makes a second event |
| Confirms a preview | Reads the calendar again, then writes, or shows a new preview | Writes an outdated one |
| Types a second question while one is running | Drops the first | Shows both answers |
| Asks to forget | Shows exactly what will go and asks | Deletes at once |
| Asks to use a stopped line again | Asks first | Restores it by itself |
| Undoes | Puts back the time and the event as they were | Leaves a copy |
| Goes offline | Says so and works from what is on the phone | Pretends to be up to date |

## Content pool

| Content | Type | Safety boundary |
| --- | --- | --- |
| 38 strength and core movements ([library](../recommend-agent/data/movements.json)) in five groups: legs pushing 11, hips and back of the legs 7, upper body pushing 8, pulling 6, core 6 | Sets with reps or seconds, a rest countdown | Only with equipment the person has; eight hard steps open only after the easier one is mastered; "can't do" is never planned; at most 10 sets a week for each main pattern |
| 5 easy movements for rainy breaks | Six minutes, by the clock | Four of the five need no equipment; between 12:00 and 20:00 only |
| Runs, walks and other activities from the person's own history | A calendar entry | Weekly load limit, rest after poor sleep, a lighter time before a race |
| Shoe advice | Up to four lines and links | Text and pages from the search, never a purchase |
| Answers about the plan or memory | Text | Pain or illness gets "see a professional" and no remedy |

## Technical specification

[Architecture](ARCHITECTURE.md), [the plan for this version](tech-plans/0.1.0-real-week.md), [the hand-offs](../contract/AGENTS.md), [the decisions](adr/README.md).

## What the AI must do

- Propose in a fixed shape, and only things that rest on what it was given.
- Read a typed request right in at least 90% of cases, plan a week that passes every check in all of them, and obey no order hidden in a name. The pass marks are in [the eval](../app/README.md#real-model-eval).
- Read a sentence within 3.5 seconds, on average and in 95% of cases.
- Be replaceable: any service with one of the two supported APIs, and a rule-based answer when none can be reached.

Measured so far: the first line's sentences, on four models, with the prompts before 2026-12-21.1. The rest hasn't been measured on the present prompts.

## When something is wrong

| Situation | What the person sees |
| --- | --- |
| No key, or it is refused | Today says to connect one or check it; plan, calendar and memory keep working |
| The service is busy or offline | Simple word matching for sentences; the rules' week; a plain line saying so |
| Calendar access off | The plan stays in the app; a notice with a way to turn it on |
| A calendar entry couldn't be written | A line where the person acted, until it works |
| Health can't be read | What was there before stays |
| The store can't be opened | The app opens on an empty one and keeps the old file for 30 days |
| Google sign-in ended | Settings says so; the last reading stands for the days it covers |

## Corner cases

- Sunday: the week runs through the next Sunday.
- A clock change inside the week; a trip to another time zone.
- An event across midnight, or an all-day event away from home.
- The same event on the iPhone's and on Google's calendar counts once.
- A phone locked all night: the checks do less and catch up at the unlock.
- An evening with room for less than 15 minutes: the workout stays where it is.

## Boundary acceptance cases

| Boundary | Just inside | Just outside |
| --- | --- | --- |
| A typed sentence | 2,000 characters are read | 2,001 are kept and not sent |
| A habit | 3 of 4 weeks | 2 of 4 is not one |
| A comparison with the past | 14 days of data | 13 days: none is made |
| Shoes | 480 km: heads-up; 640 km: replace | 479 km: nothing |
| Notifications | The sixth of a day is sent | The seventh isn't |
| A shortened workout | 15 minutes | Under 15: not moved |
| A home session | The longest length set in My rules | A minute more fails the check |

## Boundary cases added by engineering

- The answer arrives after Cancel, after "Forget everything", or after the service was changed: it writes nothing.
- An answer cut off for length is asked for once more with twice the room.
- One unreadable row in a saved list loses that row, not the list.
- A calendar with more events than were read is treated as not known from there on, not as free.
- The AI key left by a deleted app is removed at the next install's first launch.

## Analytics events

None. The app has no analytics and sends none. Logs stay on the phone.

## Launch metrics

There is no public launch planned and nothing is measured from outside. For a first group of invited people, asked by hand after two weeks: how many sessions they added and did, how often a move helped or annoyed, and whether they turned anything off. Aim: at least half say a move saved a session, and nobody finds an event they didn't expect.

## Acceptance scenarios for each platform

| Platform | Scenario |
| --- | --- |
| iPhone, iOS 18 or later | Everything in [Acceptance](ACCEPTANCE.md) |
| Smallest and largest iPhone, largest text size, dark mode, VoiceOver, Reduce Motion | [Screen checks](design-qa.md) |
| iPad, Mac, Apple Watch | Not made for them. Workouts from a watch arrive through Apple Health |

## Acceptance checklist

- [ ] Every P0 and P1 row in Acceptance has a result for this build
- [ ] The core promises were tried by hand on a real iPhone, with a real calendar
- [ ] The product owner went through each feature
- [ ] An older install was updated and kept its data
- [ ] The real-model eval passed with the current prompts on at least one service
- [ ] [Privacy](PRIVACY.md) was compared with the build

## Risks

| Risk | What is done | What stays |
| --- | --- | --- |
| A wrong change on a real calendar | Only its own events; preview; read again before writing; Undo | When a workout is moved in the app and in the Calendar app at the same time, the calendar's time wins; the other is one Undo away |
| A plan that is too hard for someone | Load and set limits in code; easier steps; "Too hard" | It can't see a person's form or an injury they don't mention |
| Health facts reach an outside service | A small table only, to one service the person chose | That service's own terms |
| Few people have an AI key | Clear steps; most of the app works without | Still the hardest step |
| A service changes its API | Eleven services and a custom address; rules as fallback | Only four models were measured, through FAL |
| iOS runs the background check late | Everything is checked again on opening | A move may be announced late |

## Rollout in steps

1. **Now:** build it yourself from this repository.
2. **Next, once the checklist above is done:** a handful of invited people through TestFlight. Needs a paid developer account.
3. **Later, only if step 2 goes well:** the App Store. Needs a privacy page, Google's review of the sign-in, and more languages.

Each step can stop at the one before; nothing in the app depends on the next.

## Parts that can be taken out

Each has a switch or a clear border, and the rest works without it: shoes (`Gear/`), rainy-day breaks (`Weather/RainSnacks.swift`), Google Calendar (no client id, no button), movements picked by AI (the rules' own stand in), the tour.

## Kept for later

- English only. Answers appear whole, not word by word.
- There is no automatic comparison of screenshots.
- Services other than the four measured models are still to be tried with a real key.
- Debug and Release builds share one app id, so they replace each other on a phone.
- The saved store has one version so far; the first change to a model brings the first real migration.
