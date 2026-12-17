# Contributing

Issues are welcome. The [licence](LICENSE) does not allow changed copies, so pull requests from outside are not taken.

How a change gets from an idea into Evergreen. Setup is in [LOCAL_DEV.md](LOCAL_DEV.md), builds for other people in [RELEASE.md](RELEASE.md). One person maintains the project, so the review below is done by the owner or by an agent that didn't write the change.

## The rules that don't bend

1. Nothing is pushed to `main`, released or paid for without the owner's yes.
2. No key, personal data or local path in the repository, a picture or a log.
3. A test report belongs to one commit. New code, new report.
4. No requirement is dropped, no test deleted and no check loosened to get through.
5. A model proposes; code checks and writes.

## From idea to merge

1. **Write down the plan** and have it agreed: what changes, what triggers it, how it will be checked. For a feature that is a [tech plan](docs/tech-plans/TEMPLATE.md) and its rows in [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md); for a bug, an issue, and an entry in [docs/INCIDENTS.md](docs/INCIDENTS.md) when data, privacy or a main path was hit. The entry comes before the fix.
2. **Branch** from `main`: `feat/...`, `fix/...` or `docs/...`.
3. **Build it** in small commits, with the test that goes with each change. For a bug, first a test that fails on the old code.
4. **Test it** in the three layers in [AGENTS.md](AGENTS.md#test-in-three-layers).
5. **Open a pull request** (with the owner's yes) and fill in the template. A draft is for looking at together; it isn't ready until the report is.
6. **Review** (below). Fix, test again, review the new commit.
7. **The owner merges,** by squashing, and the branch and any worktree are deleted.

### Class A or class B

- **A:** a new feature, a change people can see, or a change to saved data or a release. All parts of the template, the full self-test, and pictures or a recording for screens.
- **B:** a bug fix, a refactor, CI, tests or docs. The commands with counts and the nearest features tried again; for a fix also the failing run before it and the passing run after.

When it is both, it is A.

### Review

Three readings, by one person or several, each written down with the commit it was for:

1. **Code and architecture:** does it do what the plan says, is it the smallest way, are failure, cancel and a late answer handled?
2. **Security and data,** when it applies (next section).
3. **Product and design:** the acceptance rows, tried by hand, and the screens against the [design guide](docs/design/DESIGN.md). Its blocking findings are closed before the merge; when no design review was asked for, the pull request says so.

Findings are blocker, high, medium or low, as [below](#severity). Blockers and highs are fixed before the merge; the others may be listed as left. An urgent fix for a blocker needs one reading instead of three, and the others follow after.

Sent back without a review: unfinished work, empty parts in the template, more than 250 commits (squash or split it), a screen change without pictures.

### Security review

Asked for when a change touches a key or the Keychain, sign-in, the calendar or Google, a call to a new or changed address, typed or outside text that reaches a model, what is sent or logged, what is kept on the phone, or a workflow or hook. The paths are listed in [`.github/CODEOWNERS`](.github/CODEOWNERS). The reviewer checks where the data comes from and goes, what happens when it is wrong or hostile, and what is left behind after "Forget everything".

For a change to **saved data** the reviewer also checks: the store's or file's version, an old store opening, protection while the phone is locked, how long it is kept, and forgetting.

### Issues

A new issue is read, then either asked about (label `needs-info`), or turned into a short brief: what is wrong or wanted, how to see it, where in the code, how to check the fix (label `ready`). A `ready` issue can be picked up by anyone, an agent included. What won't be done is closed with the reason.

## Severity

| Level | Meaning |
| --- | --- |
| Blocker | The app can't be used, saved data is lost or damaged, or a key or private data gets out |
| High | A main feature is broken and the way around it is awkward |
| Medium | One part misbehaves; planning, the calendar and workouts still work |
| Low | Wording, looks or a rare edge |

## Commits

```
type(scope): what it does, under 70 characters

Why, and anything the next reader needs. Lines of about 100 characters.
```

- **Types:** `feat`, `fix`, `refactor`, `docs`, `test`, `chore`.
- **Scope:** the part it touches: `app`, `memory`, `recommend`, `calendar`, `contract`, `ci`, `docs`.
- One change a commit, with only its own files. English.
- **A fix** ends with where the bug is written down, one line for each: `Bug-Case: EVG-2026-12-21-001` (or `#12` for an issue).
- **A large fix that isn't finished being checked** says so honestly, with two more lines: `QA-Pending: what still has to be tried, and where`, and `Independent-Review: pending` (or a link to the review).
- **A squashed commit** uses the same form; its body lists what was folded in.
- **An agent's part is named.** When a coding agent wrote some of a commit, it keeps the co-author line of that agent (`Co-Authored-By:`). The author is whoever submits it.

Commits from before 2026-12-21 don't follow this and stay as they are.

A hook checks the message. Install it once in each clone:

```sh
git config core.hooksPath .githooks
```

## Coding style

What the contract ([contract/AGENTS.md](contract/AGENTS.md)) and `./verify.sh` say comes first; then this; then habit.

**Everywhere**

- Write like the code around it. A name says what a thing is; a comment says why, not what.
- No number without a name, unless it is 0 or 1. No file of code over 800 lines.
- An error is handled or passed on, never swallowed. "Couldn't read it" and "there is nothing" are two different answers.
- Don't add a setting, layer or library until something needs it. New dependencies are asked about first and pinned.
- A shortcut taken on purpose is marked where it is, with what would replace it: `// shortcut: one page of results is enough for now; page through when a list passes 100`. `git grep "shortcut:"` lists them all.
- Tests are named for what they show, use made-up people, a fixed clock and no network.

**Swift:** Swift 6 with its concurrency checks. State people see lives on the main actor; slow work on an actor of its own. No force unwrap outside tests, except where it can't fail and the line says why. Text people read is plain, in the first person, and goes through the string catalog. Sentences the engines write are still English only.

**JavaScript** (the engines and the contract): ES modules, `const` first, no dependencies in what ships. Every exported function has JSDoc types; ESLint and `tsc` check them. Prettier does the layout (`npm run format`).

**Python** (the demo's check, the walkthrough's scripts): 3.12 or newer, run through `uv` with the versions in the `.py.lock` beside the script (`uv lock --script <file>` after a change, `uv run --locked <file>` to run it), type hints, `ruff` for lint and layout. Every call out has a time limit, and a key is read from the environment.

**Shell:** `sh`, quoted variables, `set -u`, and an exit code that tells the truth.

## Changes to this document

| Date | Change |
| --- | --- |
| 2026-12-21 | First version: classes A and B, reviews, commit form, severity, coding style |
