# How Evergreen works

Everything runs on the phone. Three agents think with the AI service the person chose, on their own key; code checks what they propose and is the only thing that writes.

## The parts

| Part | Folder | What it does |
| --- | --- | --- |
| App | `app/` | SwiftUI. Holds the plan, writes the calendar, keeps the key, shows the screens and passes values between the agents |
| Memory | `memory-agent/` | Turns Apple Health data into exact facts each day. Once a day the model proposes what to remember; code keeps only what the facts support |
| Recommendations | `recommend-agent/` | Computes what the model needs to plan a week and checks every proposed week against safety rules. With My rules on, it also plans the week at home day by day and builds each session's movements, sets and reps from its movement library, in code |
| Calendar | `calendar-planner/` | Finds where a session fits around real events and re-plans when something moves. Built on [Plan Calendar](https://github.com/tony-workbench/plan-calendar) |
| Contract | `contract/` | The shapes every part agrees on, and a test that runs the three engines together |

The three engines are JavaScript bundles run in JavaScriptCore. They make no network calls. Why it is built this way is in [the decisions](adr/README.md): [engines in JavaScript](adr/0001-engines-in-javascript.md), [no server](adr/0002-no-server-own-key.md), [code checks](adr/0003-model-proposes-code-checks.md), [the store](adr/0004-on-device-store.md).

## One day

1. **Facts.** After midnight the memory engine rolls the day that ended into facts with numbers.
2. **Remember.** The model reads those facts and proposes changes to memory: add, merge, replace or ask the person. Code drops any proposal whose numbers are not in the facts. The result is a short table.
3. **Recommend.** The model reads the table and a few plain lines of limits written by code, and proposes the week. Code checks it: weekly load, rest after poor sleep, race taper, the calendar, how many sessions. A week that fails goes back to the model with the reasons, up to twice. If it still fails, code keeps the sessions that pass, or uses a rule-built week.
4. **Place.** When the person adds a session, the calendar engine finds its time. If nothing else has to move it is added at once; otherwise the person sees a preview and confirms.
5. **Feedback.** "Not now" stops the habit that session came from. Done and missed sessions become tomorrow's facts.

A sentence typed in Ask goes to the agent it belongs to. Requests to forget or delete are recognised by code and always ask first.

## When something fails

![One request to the model: the normal path, and what happens with no key, a refused key, a time-out, an answer that fails the check, a late answer, a changed calendar and a restart](tech-plans/request-flow.svg)

| What fails | What happens | Tested by |
| --- | --- | --- |
| Offline, busy or timed out | Three tries inside a time limit, then the rules answer and the screen says so | `RetryTests`, `CalendarFlowTests` |
| The key is refused | Said at once, no second try | `EngineTests` |
| The answer doesn't pass | Sent back with the reasons, then the parts that pass or the rules | `PlanAgentTests`, `ContentAgentTests` |
| The answer comes too late | Dropped; nothing is written | `AskFlowTests`, `OrchestratorTests` |
| The calendar changed meanwhile | A new preview | `PlacementOutcomeTests` |
| The calendar refuses | The plan stands, a line says the event is missing, the next sync tries again | `PlacementOutcomeTests` |
| The app restarts or the phone is locked | Everything kept comes back; work waits for the unlock | `KeptStoreTests` |

The same in words, with the time limits: [the plan for 0.1.0](tech-plans/0.1.0-real-week.md#architecture).

## Rules that hold everywhere

- A model proposes; code checks and executes.
- Memory comes only from data, never from what was recommended.
- Nothing is on the calendar until the person adds it. A meeting on an added workout is a question; it moves only on a yes. What the person changes or deletes on the Evergreen calendar goes into the plan and is never written back. One move code makes by itself: on a day at home with no time picked, to the day's next time when a time passed twenty minutes ago without a start, as the reminder says (off with "Keep reminding me until I’ve trained" off, or once a time is picked).
- Every suggestion names what it is based on, and only things that are true.
- Forgetting deletes.

## Checking the model

`app/scripts/eval-real-ai.sh` runs the agents against the real model: typed sentences the prompts have never seen, weeks for different people in different situations, and daily memory updates. Where the model falls short the fix is more checking and clearer instructions around it, not a larger model.
