# Working on Evergreen

For anyone, person or coding agent, who changes this repository. Folders with rules of their own have an `AGENTS.md`; read it before working there. Claude Code reads this file through `CLAUDE.md`. Notes that are only yours go in `CLAUDE.local.md`, which git ignores. Where another note disagrees with this file, this file wins.

## Read first

1. [README.md](README.md): what the app is, and the way to every other document.
2. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) and [contract/AGENTS.md](contract/AGENTS.md): the parts and what passes between them.
3. [LOCAL_DEV.md](LOCAL_DEV.md): setup, commands, when something goes wrong.
4. [CONTRIBUTING.md](CONTRIBUTING.md): commits, reviews, coding style.

A change that crosses a border needs more:

| What changes | Read, and keep in step |
| --- | --- |
| A value between an engine and the app | `contract/AGENTS.md`, `contract/schemas/`, `app/Evergreen/Agent/Handoff/`, the engine's `docs/PHONE.md`; run `HandOffTests` |
| What an agent does, or the order of steps | `app/Evergreen/Agent/Orchestrator.swift`, `docs/AGENT-CAPABILITIES.md` |
| A prompt | [PROMPTS.md](PROMPTS.md); raise its version and run its eval section |
| How a memory is made, kept or forgotten | `memory-agent/docs/MEMORY-LOGIC.md` and `MEMORY-STATES.md`, `app/Evergreen/Model/MemoryModel.swift` |
| Anything kept on the phone | `app/Evergreen/Model/Storage/`, `Model/ForgetEverything.swift`, [docs/PRIVACY.md](docs/PRIVACY.md) |
| Calendar writes or Google sign-in | `app/Evergreen/CalendarSync/`, `CalendarWritesTests`, `GoogleCalendarTests` |
| What leaves the phone | `OutboundHostsTests`, README "What leaves your phone", `PrivacyInfo.xcprivacy` |
| The live demo or the film | `docs/demo/`, `scripts/demo/`, [docs/demo-script.md](docs/demo-script.md), `scripts/walkthrough/` |
| A screen or motion | [docs/design/DESIGN.md](docs/design/DESIGN.md), [docs/design-qa.md](docs/design-qa.md) |
| Debug launches | `app/Evergreen/Views/Debug/`, `Background/UITestSeed.swift`; they stay inside `#if DEBUG` |

## How to work

- **Say the plan first.** Look, then write down what will change, what triggers it and how it will be checked, and wait for the owner's yes before changing behaviour people see. Reading is always fine.
- **Make the smallest change that does the job,** one that can be checked. When in doubt, read the code; a document, this one included, can be behind it.
- **A model proposes, code checks and writes.** Never let a model's answer reach the calendar, the memory or the screen without the check that belongs to it.
- **UI without a design file:** use the design guide's tokens and components, start from the nearest screen that exists, and write any new decision in the guide's log.
- **Several agents:** each owns named files. A reviewer only reads and runs checks; it never edits. Report changes needed in someone else's files instead of making them.
- **Read the state again** (branch, files, the live setting) just before you change it.

## What needs the owner

The owner is [@tony-workbench](https://github.com/tony-workbench). These rules hold from 2026-12-21, when this file was written; where each comes from is in the last column.

| Action | Who decides | From |
| --- | --- | --- |
| Reading, local edits, `./verify.sh` | You | This file |
| Opening a pull request, drafts too | The owner, each time | [CONTRIBUTING](CONTRIBUTING.md) |
| Merging or pushing to `main` | The owner, each time; opening was not approval to merge | [CONTRIBUTING](CONTRIBUTING.md) |
| Giving anyone a build or tagging a release ([RELEASE.md](RELEASE.md)) | The owner; from the branch the owner named, after `./verify.sh --app` | [RELEASE](RELEASE.md) |
| A paid call: the real-model eval, images, video | The owner | This file |
| Repository, Google Cloud or Apple account settings | The owner, who does it | [CONTRIBUTING](CONTRIBUTING.md#security-review) |

Nothing is pushed or released without the owner's yes, there is no direct release command, and `./verify.sh` runs first.

## Secrets and private data

- Never start a sign-in, read a token, use someone else's credentials or change cloud permissions.
- With read-only access, only read.
- Never print, log or pass on a key, token, password or code. When looking at settings print the names, not the values; filter the output of a command that may show one; read a secrets file inside a script that catches its own errors, so the raw text never lands in a message.
- An investigation is read-only. In its report shorten ids and leave out keys, signed links and paths to private files.
- Test data is made up. Never put real health, calendar or location data in a fixture, a log or a picture.
- Before anything touches real data, a key or a release, ask for the security review in [CONTRIBUTING.md](CONTRIBUTING.md#security-review).

## Test in three layers

1. **Code:** `./verify.sh`: engines, contract, home-week eval, lint, format, types, secret scan. It says so when the app was not checked.
2. **The app:** `./verify.sh --app`, then the changed path by hand on a seeded launch, the error and empty states included.
3. **A real iPhone:** the parts a simulator can't show: Health, the calendar, notifications, the lock screen, motion. What wasn't tried on a phone is said to be left.

A change to a prompt or a model step also needs the real-model eval, with numbers before and after.

## Review, fix, review again

1. Read the whole diff and run the checks. Give each finding a severity and a place.
2. Fix the cause, with a test that fails on the old code.
3. Review the new commit again, from the start. A verdict holds only for the exact commit it was given for.
4. Stop when a pass finds nothing blocking or high. The same finding coming back twice means the approach is wrong: stop and say so.

Never drop a requirement, delete a test or loosen a check to get through.

A **test report is not accepted** when it is for an older commit, says "passed" without counts, links to something that doesn't open, leaves out the error paths, shows one picture for a changed screen, or lets a green CI stand in for the self-test. The form is the [pull request template](.github/PULL_REQUEST_TEMPLATE.md).

## Every report says

What was done; what was not done; what was checked, with counts, at which commit; what was not checked; the next step and who takes it. Say it plainly when something is untested.

## Mistakes made before: check these every time

- [ ] An engine changed but its `dist` wasn't copied into the app and `docs/demo/engines/`. `./verify.sh` compares them.
- [ ] A failed read was treated as "nothing there" and good data was replaced by nothing.
- [ ] A slow answer arrived after "Forget", Cancel or a newer request and was written anyway.
- [ ] Something new is kept about the person but `KeptHistory` doesn't clear it.
- [ ] A file is read in the background while the phone is locked.
- [ ] A screen says done before the write has succeeded.
- [ ] A model names a memory key, a movement or a day that wasn't in its input.
- [ ] A name typed by the person goes into a prompt without `QuotedData.name`.
- [ ] A long word or the largest text size is cut off; a switch or outline can't be seen in dark mode.
- [ ] A clock change, Sunday or the end of a month: is "this week" still right?
- [ ] A sentence from the evals ended up in a prompt.
- [ ] The README's numbers were edited by hand. They come from the eval.

What went wrong and what now guards against it is in [docs/INCIDENTS.md](docs/INCIDENTS.md); add to this list from there.

## Style

[CONTRIBUTING.md, "Coding style"](CONTRIBUTING.md#coding-style) has the rules for all code and for Swift, JavaScript and Python. The tools' own settings are `eslint.config.mjs`, `.prettierrc.json`, `tsconfig.json` and `ruff.toml`; screens follow the design guide.
