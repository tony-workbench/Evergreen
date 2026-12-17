# Incidents

Bugs that touched data, privacy, the calendar or a main path. An entry is written **before** the fix, and stays after it. Smaller bugs live in issues and the [changelog](../CHANGELOG.md).

## Rules

- **Id:** `EVG-YYYY-MM-DD-NNN`, the day it was written down and a number counting from 001 that day. A fix names it in its commit (`Bug-Case:`).
- **Title:** what goes wrong, not what was done about it.
- **Status:** one of five, nothing else.

| Status | Needs |
| --- | --- |
| observed | It was seen happening; the cause isn't known |
| open | The cause is known; nothing lasting prevents it yet |
| mitigated | Something prevents it, but part of the proof is missing, such as a run on a real iPhone |
| guarded | A test that fails on the old code, the fix, and the check on a real iPhone where it matters |
| superseded | A later entry or design replaces it; say which |

## Template

```
### EVG-YYYY-MM-DD-NNN: what goes wrong

- Status:
- Surface: (screen, engine or service)
- Platforms: (iPhone, simulator, iOS)
- Symptom:
- Trigger:
- Root cause:
- Violated invariant:
- Evidence:
- Required protection:
- Failure recovery: (what happens to people already hit)
- Regression coverage: (test names)
- Real-device verification: (phone, build, date, or "still to do")
- Guide update: (what changed in AGENTS.md, or "none, because ...")
```

## Entries

The nine of 2026-12-21 came out of a read-through of the whole code. Nobody reported them, and no build had been given out. They are fixed, each with a test written for it. The two "guarded" ones were also checked on a real iPhone's calendar (`RealCalendarTests`); the others were not yet tried by hand on a phone. The one of 2026-12-23 was seen on Today while filming the app.

| Id | What goes wrong | Status |
| --- | --- | --- |
| [001](#evg-2026-12-21-001-a-failed-calendar-write-looks-like-a-success) | A failed calendar write looks like a success | mitigated |
| [002](#evg-2026-12-21-002-forget-everything-leaves-workouts-and-health-history-behind) | "Forget everything" leaves workouts and health history behind | mitigated |
| [003](#evg-2026-12-21-003-a-memory-answer-is-written-after-the-person-forgot) | A memory answer is written after the person forgot | mitigated |
| [004](#evg-2026-12-21-004-a-stopped-memory-is-restored-without-a-yes) | A stopped memory is restored without a yes | mitigated |
| [005](#evg-2026-12-21-005-a-failed-health-reading-empties-sleep-and-heart-rate) | A failed Health reading empties sleep and heart rate | mitigated |
| [006](#evg-2026-12-21-006-an-overfull-google-calendar-is-planned-as-free) | An overfull Google calendar is planned as free | mitigated |
| [007](#evg-2026-12-21-007-dont-cancel-is-read-as-cancel) | "Don't cancel" is read as cancel | mitigated |
| [008](#evg-2026-12-21-008-a-time-changed-in-the-calendar-app-is-put-back) | A time changed in the Calendar app is put back | guarded |
| [009](#evg-2026-12-21-009-a-workout-more-than-three-weeks-ahead-is-written-again-and-again) | A workout more than three weeks ahead is written again and again | guarded |
| [12-23-001](#evg-2026-12-23-001-todays-strength-is-suggested-again-after-it-is-done) | Today's strength is suggested again after it is done | guarded |

### EVG-2026-12-21-001: a failed calendar write looks like a success

- Status: mitigated
- Surface: Today, calendar sync
- Platforms: iPhone, all supported iOS versions
- Symptom: the plan says a workout was added or moved while the calendar has no such event.
- Trigger: the calendar refuses a write, for example a full disk or access taken away meanwhile.
- Root cause: the error went to the log only, and the write had no result the screens could read.
- Violated invariant: the app says something is done only after it is.
- Evidence: reading `CalendarSync.swift`; not seen in use.
- Required protection: a write returns written, partly written or failed, and the screen says it.
- Failure recovery: the next sync writes what is missing.
- Regression coverage: `PlacementOutcomeTests.aCalendarThatCannotBeWrittenIsSaidUntilItCan`
- Real-device verification: still to do
- Guide update: AGENTS.md, "says done before the write has succeeded"

### EVG-2026-12-21-002: "Forget everything" leaves workouts and health history behind

- Status: mitigated
- Surface: What I remember, Ask
- Platforms: iPhone, all supported iOS versions
- Symptom: after "Forget everything" the workout log and the cached health history are still on the phone.
- Trigger: every use of it.
- Root cause: each part cleared its own data and no list said what is kept.
- Violated invariant: forgetting deletes.
- Evidence: comparing what is written with what was cleared.
- Required protection: one list of everything kept (`KeptHistory`), cleared in one place.
- Failure recovery: using "Forget everything" again in the new build clears what stayed.
- Regression coverage: `ForgetEverythingTests.everyKeptTraceGoesAndTheSettingsStay`
- Real-device verification: still to do
- Guide update: AGENTS.md, "`KeptHistory` doesn't clear it"; `docs/PRIVACY.md` lists what is kept

### EVG-2026-12-21-003: a memory answer is written after the person forgot

- Status: mitigated
- Surface: daily memory update
- Platforms: iPhone, all supported iOS versions
- Symptom: facts the person has just forgotten are on the list again.
- Trigger: "Forget everything" while the daily request is still waiting for its answer.
- Root cause: the answer was written without looking whether it was still wanted.
- Violated invariant: work begun before a forget writes nothing after it.
- Evidence: reading `Orchestrator.swift`; reproduced by a scripted slow answer in the test.
- Required protection: a counter that forgetting raises, checked before every write, and the engine refusing an update that no longer fits.
- Failure recovery: forget again.
- Regression coverage: `OrchestratorTests.aLateMemoryAnswerWritesNothingAfterForgetting`, `ForgetEverythingTests.aLateMemoryUpdateIsRefused`
- Real-device verification: not needed for the cause; part of the next run on a phone
- Guide update: AGENTS.md, "a slow answer arrived"

### EVG-2026-12-21-004: a stopped memory is restored without a yes

- Status: mitigated
- Surface: Ask
- Platforms: iPhone, all supported iOS versions
- Symptom: a sentence about a stopped habit brings it back at once, while stopping and forgetting ask first.
- Trigger: the model uses its restore tool.
- Root cause: that tool acted by itself; the others only put up a card.
- Violated invariant: a model never changes memory; the person does.
- Evidence: reading `MemoryAgent.swift`.
- Required protection: every tool that changes memory only asks.
- Failure recovery: stop the line again in What I remember.
- Regression coverage: `MemoryAgentTests.theAgentsToolsOnlyAskAndThePersonsConfirmDoesIt`
- Real-device verification: not needed for the cause; part of the next run on a phone
- Guide update: `docs/ACCEPTANCE.md` lists every way in and whether it asks

### EVG-2026-12-21-005: a failed Health reading empties sleep and heart rate

- Status: mitigated
- Surface: Apple Health
- Platforms: iPhone, all supported iOS versions
- Symptom: sleep and resting heart rate vanish from what the plan rests on until the next good reading.
- Trigger: the reading fails, for example with the phone locked.
- Root cause: an error and "no data" both came back as an empty list.
- Violated invariant: "couldn't read" is never treated as "nothing there".
- Evidence: reading `HealthReader.swift`.
- Required protection: a failed reading gives no value, and the older one is kept.
- Failure recovery: by itself, at the next good reading.
- Regression coverage: `KeptDataTests.aFailedSleepOrHeartRateReadKeepsWhatWasThere`
- Real-device verification: still to do, with the phone locked
- Guide update: AGENTS.md, "a failed read was treated as nothing there"

### EVG-2026-12-21-006: an overfull Google calendar is planned as free

- Status: mitigated
- Surface: Google Calendar
- Platforms: iPhone, all supported iOS versions
- Symptom: a workout is suggested on top of an event.
- Trigger: a calendar with more events in the span than the app reads.
- Root cause: reading stopped at the limit and the rest of the span counted as empty.
- Violated invariant: time that wasn't read isn't free.
- Evidence: reading `GoogleCalendarAPI.swift`.
- Required protection: remember from when on it is unread, and plan nothing there.
- Failure recovery: none needed; suggestions are made again.
- Regression coverage: `GoogleCalendarTests.aCalendarTooFullToReadIsSaidToBeUnreadFromThereOn`, `PlacementOutcomeTests.timeGoogleWasTooFullToReadIsNotPlannedAsFree`
- Real-device verification: still to do, with a real account
- Guide update: the same line as 005

### EVG-2026-12-21-007: "don't cancel" is read as cancel

- Status: mitigated
- Surface: Ask
- Platforms: iPhone, all supported iOS versions
- Symptom: "Don't cancel my run" puts up a preview that cancels it.
- Trigger: a verb the sentence takes back, mostly when code reads the sentence because the AI can't be reached.
- Root cause: the word matching looked at the verb and not at what stands before it.
- Violated invariant: when in doubt, change nothing.
- Evidence: reading `MemoryCommand.swift` and `CalendarAgent.swift`.
- Required protection: a taken-back verb is recognised before anything is previewed.
- Failure recovery: none needed; a preview writes nothing until it is confirmed.
- Regression coverage: `AskFlowTests.notToCancelIsAnsweredAndNothingIsPreviewed`, `RuledOutTests`
- Real-device verification: not needed for the cause; part of the next run on a phone
- Guide update: none, because it is one sentence pattern with its own test

### EVG-2026-12-21-008: a time changed in the Calendar app is put back

- Status: guarded
- Surface: calendar sync
- Platforms: iPhone, all supported iOS versions
- Symptom: the person drags an Evergreen event in the Calendar app, and later it is back at the planned time. A deleted event came back too.
- Trigger: the next write of the plan.
- Root cause: the plan in the app was the only truth; a change outside it wasn't read back.
- Violated invariant: what the person changes themselves stands. The owner decided on the same day that this holds for the calendar too.
- Evidence: reading `EventWriter.swift` and `CalendarSync.swift`.
- Required protection: before writing, compare the plan, the times last written and the event. Times the app didn't write are the person's, and the plan takes them over. An event counts as deleted only when it is missing in two readings with time between them.
- Failure recovery: Undo on the change; "Put it back" for a deleted workout.
- Regression coverage: `CalendarEditTests`, `CalendarTakeOverTests`, and `CalendarSyncTests` for the title and notes
- Real-device verification: `RealCalendarTests` on an iPhone 14 with iOS 27.2.1, 2026-12-21, with a second event store making the person's changes
- Guide update: none, because the rule is in `docs/ARCHITECTURE.md` and rows 6.17 to 6.25 of `docs/ACCEPTANCE.md`

### EVG-2026-12-21-009: a workout more than three weeks ahead is written again and again

- Status: guarded
- Surface: calendar sync
- Platforms: iPhone, all supported iOS versions
- Symptom: several copies of the same run on the Evergreen calendar, weeks before a race.
- Trigger: asking for a race more than about four weeks away and confirming the runs before it.
- Root cause: a sync read back 21 days only, so it never found the later events and made them again.
- Violated invariant: one workout has one event.
- Evidence: reading `CalendarSync.swift` and `EventWriter.swift`; not seen in use.
- Required protection: a sync reads back as far as the last entry planned or written.
- Failure recovery: copies are removed at the next sync that reads that far.
- Regression coverage: `CalendarWritesTests.aRunFiveWeeksAheadHasOneEventHoweverOftenItSyncsAndUndoRemovesIt`
- Real-device verification: `RealCalendarTests` on an iPhone 14 with iOS 27.2.1, 2026-12-21, with a second event store making the person's changes
- Guide update: none, because the rule "one workout has one event" was there already; the test calendar now has the same window as the real one

### EVG-2026-12-23-001: today's strength is suggested again after it is done

- Status: guarded
- Surface: Today, Ask, the week the plan engine makes
- Platforms: iPhone, all supported iOS versions
- Symptom: Today says "Today's home workout is done." and, above it, still suggests today's strength session. "Add all" puts it on the plan and the calendar.
- Trigger: the day's strength is done before its suggested hour while the suggestion isn't on the plan: finished on the workout page, done another way, or read from Apple Health.
- Root cause: whether a suggestion is open was decided from the answers and the plan alone, never from what was done. The plan engine was told `doneToday` but used it only to share out the week's focuses: its own week still held today's session, and `checkPlan` sent back a week without one.
- Violated invariant: a day at home has one strength session.
- Evidence: seen in the seeded home flow (`-uiTest home`); the engine gives today's session with `doneToday` true and false alike.
- Required protection: one place says whether a suggestion is open, and it knows the day is done; the engine plans, asks for and accepts no strength on a day that is done.
- Failure recovery: "Not now" on the suggestion, or Undo if it was added; the next build stops showing it.
- Regression coverage: `DoneTodayTests`, `KeyPathUITests.testStartDoEverySetAndFinish`, and the tests of a done day in `home-rules.test.mjs` and `demo.test.mjs`
- Real-device verification: iPhone 14 with iOS 27.2.1, 2026-12-23: `DoneTodayTests` fails with the old code and passes with the fix; the seeded home flow shows the next day's session after Finish
- Guide update: none, because the rule belongs to one feature; `recommend-agent/docs/HOME.md` has it
