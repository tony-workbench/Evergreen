# Glossary

The words of this project, as the code uses them. The exact shapes are in [contract/AGENTS.md](contract/AGENTS.md).

| Word | Meaning |
| --- | --- |
| Agent | A step where a model proposes something and code checks it: memory, recommendation (the week and the movements) and calendar |
| Basis | What a suggestion rests on, shown under "Why": remembered lines and free time |
| Block | One proposed entry in a calendar preview: new, moved, resized or cancelled |
| Brief | The short text a model gets before it answers. For memory, also the plain lines of facts used until there is a table |
| Bundle | An engine built into one JavaScript file that the app ships |
| Contract | The shapes the engines and the app agree on, as schemas with tests |
| Day kind | Each day under My rules is **home** (gets a session), **out** (none) or **rest** (none) |
| Engine | The code, without a model, of one part: memory, recommendation, calendar |
| Evidence | The day's computed facts, each with an id a memory can cite |
| Evergreen calendar | The one calendar the app makes and writes; it never writes to any other |
| Fact | A number and its window, computed from Apple Health. Never advice |
| Fallback | The rules' own answer, used when the model can't be reached or can't pass the check |
| Focus | What a session at home trains: full body, upper or lower |
| Guard | A rule in code a proposal must pass, such as "nothing on top of a meeting" |
| Habit (usual slot) | The same activity on the same weekday and hour in at least 3 of the last 4 weeks |
| Hand-off | A typed value the app passes from one agent to the next. Agents never call each other |
| Intent | A sentence turned into one calendar change: add, move, resize, cancel or race |
| Memory row | One remembered statement with its key, data and state |
| Memory table | The saved and confirmed rows, at most 25, that the planner reads |
| My rules | What the person decided: rest days, hours, length, equipment, movements to leave out, home. Kept apart from memory, which is what was noticed |
| Outcome | Whether a planned session happened; tomorrow's evidence |
| Plan | What the person added. It is on the Evergreen calendar when calendar access is on |
| Preview | A change shown before it is written; only Confirm writes it |
| Repair | Sending an answer back to the model with exactly what was wrong |
| Roll | The memory engine working out the facts for a day again |
| Seeded launch | A debug start (`-uiTest ...`) on made-up data, saving nothing |
| Session | One workout proposed or planned: day, start, minutes, activity |
| Slot defence | Finding a free time for an added workout that a meeting landed on, and asking whether to move it |
| Stopped | A remembered line the person turned off. It isn't used or proposed again until restored |
| Suggestion | A session on Today that the person hasn't answered yet |
