# The states of a memory

What can happen to one memory of the agent (`agent.json`), who can make it happen, and what never happens. `tests/agent-states.test.mjs` tries every action in every state it can reach, with the real functions of `src/agent/`, and fails when this table and the code differ.

| State | Meaning | In the planner's table |
| --- | --- | --- |
| candidate | A question to the person: "Is this right?" | no |
| saved | Written from the evidence | yes |
| confirmed | The person said it is right | yes, first |
| rejected | The person said no, or stopped it | no |
| superseded | Replaced by a newer memory in the same slot | no |
| inactive | No evidence for 35 days, or the evidence now says otherwise | no |

## Moves

"Code" is the daily run (`src/agent/apply.mjs`). `none` is before the memory exists, `deleted` is after it is really gone.

| From | To | Who | When |
| --- | --- | --- | --- |
| `none` | `saved` | code | ADD |
| `none` | `candidate` | code | REVIEW, or a guard asks first |
| `candidate` | `confirmed` | the person | Yes to the question |
| `candidate` | `rejected` | the person | No to the question, or stop |
| `candidate` | `inactive` | code | 35 days without evidence |
| `saved` | `confirmed` | the person | Confirm |
| `saved` | `rejected` | the person | Stop |
| `saved` | `superseded` | code | SUPERSEDE |
| `saved` | `superseded` | the person | Yes to a question about it |
| `saved` | `inactive` | code | 35 days without evidence |
| `confirmed` | `rejected` | the person | Stop |
| `confirmed` | `superseded` | code | SUPERSEDE |
| `confirmed` | `superseded` | the person | Yes to a question about it |
| `confirmed` | `inactive` | code | 35 days without evidence |
| `inactive` | `rejected` | the person | Reject |
| `rejected` | `saved` | the person | Restore |
| `superseded` | `saved` | the person | Forgetting a day deleted the memory that replaced it |
| `candidate` | `deleted` | the person | Forget |
| `saved` | `deleted` | the person | Forget |
| `confirmed` | `deleted` | the person | Forget |
| `rejected` | `deleted` | the person | Forget |
| `superseded` | `deleted` | the person | Forget |
| `inactive` | `deleted` | the person | Forget |

Code also deletes the oldest superseded memories of a slot; the latest 3 stay.

## What always holds

- A slot has at most one memory in use (saved or confirmed) and one open question.
- Only the person confirms, rejects, or brings a rejected memory back.
- A stopped slot shows nothing and takes no answer until the person restores it.
- Forgetting deletes the memory, its evidence, its question and its log. A kind of fact that was forgotten stays out until the person allows it again; no daily run brings it back.
- An answer that arrives after a forget writes nothing: the evidence it cites is gone.
- One day's evidence is applied once.

The test follows one slot with two wordings. Memories that expired or were replaced count once, whatever they say, so the search ends.
