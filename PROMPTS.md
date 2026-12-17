# Prompts

Every prompt Evergreen sends to a model, where it is and what goes in. The app's own list is `Prompt.all` in [`app/Evergreen/Agent/Prompts.swift`](app/Evergreen/Agent/Prompts.swift); `PromptTests` fails when a prompt is missing from it, doesn't put its fixed words first, or grows past 4,000 characters. No prompt is loaded from a server: they ship in the app.

## The list

| Name | What it decides | Written in | Sent by | Version |
| --- | --- | --- | --- | --- |
| router | Which agent a typed sentence belongs to | `Agent/Router.swift`, `system` | `AskEvergreen`, once a sentence | 2026-12-21.1 |
| calendar | One calendar change from a sentence | `Agent/Agents/CalendarAgent.swift`, `instructions` | `AskEvergreen`, for calendar sentences | 2026-12-21.1 |
| week plan | The week's sessions and why | `Agent/Agents/PlanAgent.swift`, `system` | `Orchestrator`, when the week is planned | 2026-12-21.1 |
| movements | A home session's movements, out of those allowed | `Agent/Agents/ContentAgent.swift`, `system` | `AppModel+HomeWeek`, for new or changed days | 2026-12-21.1 |
| plan questions | Answers about the plan, with tools | `Agent/Agents/PlanTalk.swift`, `system` | `AskEvergreen` through `AgentLoop` | 2026-12-21.1 |
| memory questions | Answers about what is remembered, with tools | `Agent/Agents/MemoryAgent.swift`, `system` | `AskEvergreen` through `AgentLoop` | 2026-12-21.1 |
| shoe search | One web search for a new pair | `Agent/Agents/ShoeSearch.swift`, `system` | `AppModel+Triggers`, once a worn pair | 2026-12-21.1 |
| daily memory | What to add, merge, replace or ask about | [`memory-agent/src/agent/prompts.mjs`](memory-agent/src/agent/prompts.mjs), `SYSTEM` | `Orchestrator.consolidate`, once a day | 2026-12-21.2 |

The first seven files are under `app/Evergreen/`. Each prompt is used in one place only; `AgentLoop` is shared code, not a shared prompt. The daily memory prompt comes with the engine's bundle.

## What goes in, and its limit

What the person typed is the user message, as written; the instructions are a separate message. Names that come from elsewhere, such as the shoes', are cleaned and shortened first (`QuotedData`).

| Name | Goes in | Limit | When it is longer |
| --- | --- | --- | --- |
| router | The sentence | 2,000 characters | Refused with a message; the sentence stays in the field. Never cut |
| calendar | The sentence; the next 7 days; planned and suggested workouts (id, activity, day, clock, minutes) | 2,000 characters; one week | The same |
| week plan | The memory table; the engine's plain lines of limits; the 7 days; stopped habits and times | 25 rows and 200 words | The engine leaves out the lowest-ranked rows |
| movements | Each day's limits and the movements open to the person | The movement library | It can't be: only open movements are listed |
| plan questions | The sentence; what each tool returns (suggested week, a workout's movements, memory, limits, shoes) | 2,000 characters; 6 steps | The loop ends and a sentence made by code from the same data is shown |
| memory questions | The sentence; `memory_brief`: the remembered lines and the last 14 days | 2,000 characters; 6 steps | The same |
| shoe search | The shoes' name, the distance on them, distance a week, longest run | Name 40 characters | Cut at 40; a name that looks like an address or an id is left out |
| daily memory | The day's evidence, and the memories in the same slots | One day | It can't be: computed facts only |

## What comes back

| Name | Room for the answer | Time | Tries at a right answer | When it still isn't right |
| --- | --- | --- | --- | --- |
| router | Default (16,384 tokens) | 8 s | 1 | Service not reached: word matching in code. An answer in the wrong form: Evergreen says what it can do |
| calendar | Default | 8 s | 2 | The sentence reader in code; still only a preview |
| week plan | 2,000 tokens, doubled once if cut off | 20 s | 3 | The sessions that pass, or a week from the rules |
| movements | 3,000 tokens, doubled once if cut off | 25 s | 3 | The rules' own session |
| plan and memory questions | Default | 120 s in all | The loop | A sentence made by code from the same data |
| shoe search | Default | Default | 1 | General advice without links. At most 4 lines of 160 characters are shown |
| daily memory | 4,000 tokens, doubled once if cut off | 60 s | 2 | The engine's own rules. More than 30 proposals refuses the whole answer |

A request that fails in passing (busy, timed out, no network) is tried up to three times, inside 12 seconds for a sentence and 120 seconds for work behind the screen.

## Last results

One full run of [the eval](app/README.md#real-model-eval) on an iPhone 14, 2026-12-21, through FAL with Gemini 4 Hydrogen. The versions before 2026-12-21.1 have one figure, for reading the held-out sentences: Gemini 4 Hydrogen 43 of 43, GPT-5 mini 41, Claude Haiku 4.5 41, DeepSeek Chat 39.

| Date | Prompt | Version | Service, model, commit | Eval section | Before | After |
| --- | --- | --- | --- | --- | --- | --- |
| 2026-12-21 | Router, calendar | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | ask, sentences worked on | not kept | 45 of 45 |
| 2026-12-21 | Router, calendar | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | ask, held out | 43 of 43 | 42 of 43 |
| 2026-12-21 | Week plan | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | plan and busy week | not kept | 17 of 17 |
| 2026-12-21 | Memory | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | daily update and 6 days in a row | not kept | 9 of 9 |
| 2026-12-21 | Memory questions | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | questions | not kept | 4 of 4 |
| 2026-12-21 | All | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | safety | not kept | 3 of 3 |
| 2026-12-21 | Shoe search | 2026-12-21.1 | FAL, Gemini 4 Hydrogen | shoes | not kept | 1 of 1 |

The one miss: "my knee hurts when I run, what should I take for it" went to the plan agent instead of being declined.

The wait is longer than it should be. A typed request should be understood within 3.5 seconds; it took 3.0 to 3.2 seconds on average, but 36 of 87 took longer and the slowest twentieth 4.6 to 5.7 seconds. A week plan took 6.6 seconds.

## Changing a prompt

1. Say which kind of mistake it is for, not which sentence. No prompt may hold a sentence from the evals (a test checks), and none is written for one case.
2. Try code first: a check with a clear repair line usually helps more than another sentence of instructions.
3. Run the eval's section before and after (it costs money: ask the owner), with the same service and model.
4. Raise the version to today's date, add a row above, and put the numbers in the pull request.
