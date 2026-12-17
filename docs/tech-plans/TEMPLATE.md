# <version>: <topic>

Plan version 0.1. Status: draft / agreed / built / dropped.

| | |
| --- | --- |
| Linked task | Issue, PRD section |
| Drafter | Who wrote it |
| Baseline branch | `main` |
| Baseline commit hash | The full hash the code was read at |
| Live baseline | The version and build people have now |
| Reviewers | Architecture review: ... Final confirmer: the owner |
| Effort estimate | For each phase; say what it rests on |
| Review before development | Date and result. No code before this line is filled |

## Goal in one paragraph

## Background and risk

What is wrong or missing now, with the evidence. What could go wrong with the change. For a removal: who still uses it.

## Entry-point inventory

Every way into the thing that changes: buttons, sentences, notifications, background work, debug launches.

| Entry point | File | What happens now | What will happen | Asks first? |
| --- | --- | --- | --- | --- |

## Architecture

The parts and who calls whom, with a figure of the normal path **and** of failure, time-out and recovery.

## Storage

What is kept, where, in which version, how long, locked or not, and what "Forget everything" does with it. The way from the old shape to the new.

## API and engine contract

Changed schemas in `contract/`, engine functions, and outside addresses. "None" is an answer.

## Core processing step

The one step that matters, as numbered lines: input, checks, output.

## Trigger and de-duplication rules

What starts it, what stops it from happening twice, and what a late answer does.

## Event definitions and event contract

None: the app sends no analytics. Log lines: category, when, and that they hold no content.

## File change list

| File | Change |
| --- | --- |

## Phased implementation

| Phase | What | Can be shown or tested by | Can stop here? |
| --- | --- | --- | --- |

## Acceptance conditions

Rows added to `docs/ACCEPTANCE.md`.

## Acceptance unit tests

Test names, and which of them fails on the old code.

## Release and rollback

What build it goes into, how to go back, what can't be undone.

## Collaboration rules

Who owns which files while this is built, and who reviews.

## Acceptance record

Filled in when the change is checked, one row for each entry point.

| Entry point | Commit and build | Where | Expected | Actual | Result | Evidence |
| --- | --- | --- | --- | --- | --- | --- |

## Open decision points

What the owner still has to choose, with a proposal for each.

## Decision points for the architecture reviewer

The two to five choices in this plan that the reviewer should agree to or turn down.

## Changes to this plan

| Version | Date | Decision |
| --- | --- | --- |
