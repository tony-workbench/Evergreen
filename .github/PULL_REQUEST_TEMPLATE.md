<!-- Keep it short, but answer every part that applies. "None, because ..." is a fine answer; an empty part is not.
Pull requests from outside are not taken; issues are welcome (CONTRIBUTING.md).
Class A fills 1 to 6. Class B fills 1, 3, 4, 5 and 6. The rules behind this form are in CONTRIBUTING.md. -->

## Class

Pick exactly one.

- [ ] **A**: a new feature, a change a person can see, or a change to saved data or a release
- [ ] **B**: a bug fix, a refactor, CI, tests or docs

## 1. What and why

- What changes, in one or two sentences:
- What it is based on (PRD section, design, tech plan, issue):
- Where it departs from that, and why (or none):
- How it works, for the next developer: what must be true first, what triggers it, what stops it happening twice:

## 2. Ready to merge (class A)

- [ ] Development and self-test are finished on this branch
- After the merge: what is tried, on which phone and build, and by whom:

## 3. Test report

This part must describe the **latest commit**. When a later commit changes code, run it again and update it.

- Result: GO / NO-GO
- Tested commit, and the commit it was compared with:
- Environment (Mac, Xcode, Node.js; simulator or iPhone model, iOS, app version and build):

| Command | Passed | Failed | Skipped |
| --- | --- | --- | --- |
| `./verify.sh` (tests per engine and contract, lint, format, types, secret scan) | | | |
| `./verify.sh --app` (Debug build and `EvergreenTests`) | | | |
| One key path in the simulator (`-only-testing:EvergreenUITests/KeyPathUITests`) | | | |
| CI on this commit | | | |

- Failures that also happen on the commit compared with (or none):
- Scripted or made up in these results (AI answers, calendar, Health; or none):
- Read back after trying it (the event in Calendar, the workout in Health, the kept file; or not needed):
- [ ] No test was skipped, no expected value loosened and no unrelated fixture changed to get here

**Self-test.** Run each case for real. The result is exactly one of `PASS`, `N/A: reason` or `FOLLOW-UP: what it needs`. A case that wasn't run is never `PASS`.

| Kind | Before → action → expected | Actual, and the evidence | Where (iPhone / simulator / seeded launch) | Result |
| --- | --- | --- | --- | --- |
| Normal path | | | | |
| Error, no permission, offline | | | | |
| Still there after a relaunch; settings | | | | |
| Data saved by an older build; going back | | | | |
| A real AI service (when the AI is involved) | | | | |

**Fix (class B bug fixes).**

- The new test on the old code (command, and the lines that fail):
- The same test on this commit:
- The nearest features, tried again:

**For whoever tries it:** which phone, which steps, what to look for. Try anything that deletes ("Forget everything", removing a key) on a seeded launch only, and note the time so the log can be found.

## 4. What a person sees

Skip this part when no screen, motion or notification changes.

Paste pictures here, not a link others can't open, before the merge, from the tested commit. One picture is not enough. Use a seeded launch (`-uiTest`): never a real person's health, calendar, location or key.

| Screen, and the way into it | Before | After | Differences: meant / not meant |
| --- | --- | --- | --- |
| Normal | | | |
| Main interaction (open, switch, confirm) | | | |
| Empty, loading, error or offline | | | |
| Without a permission or a key, when that changes what shows | | | |

- [ ] Light and dark, on the smallest and the largest iPhone, and at the largest text size; nothing cut off
- [ ] Every language the app ships in (now English only)
- [ ] Compared with [the design guide](../docs/design/DESIGN.md): tokens, components, words and motion; the guide is updated when a rule changed
- [ ] Tried on a real iPhone (model and iOS), or marked `FOLLOW-UP` above
- [ ] Motion changed: a recording of 10 to 20 seconds or key frames, seen in normal motion, with Reduce Motion on, and in a Release build. Say which of the three were seen
- A new flow: a recording from a cold start to the end of it, with the steps, expected and actual in the table above
- Design review (optional): its conclusion, and how each finding was closed

## 5. Risk

- [ ] **Security review** asked for, because this touches a key, sign-in, the Keychain, the calendar or Google, a network call, typed input that reaches a model, what is sent out, or a workflow. Otherwise: not needed
- [ ] **Saved data:** an older install still opens its store, settings and memory files. For a change in `Model/Storage/`, kept files or `memory-agent/src/store/`: the version was raised when the shape changed, an old store was opened, files are locked with the phone, how long it is kept is set, and "Forget everything" clears it
- [ ] **Prompts:** the version was raised, [PROMPTS.md](../PROMPTS.md) is updated, and the eval ran before and after (numbers below). No prompt is written for one single case
- [ ] **An engine:** `npm run build`, and its `dist/*.js` copied to `app/Evergreen/Resources/`

- Eval before → after, and any behaviour accepted as it is:
- New settings, keys or permissions, and what must be set up first (or none):
- Way back: how to undo this, to which commit or build, and what is lost:

## 6. What is left

- Not done, and deliberately not touched:
- Not checked:
- Known problems, not blocking (or none):
- Every `FOLLOW-UP` from the self-test (or none):
- Next step, and who takes it:

- [ ] Docs and CHANGELOG.md say what changed
- [ ] No keys, personal data or local paths in the diff
- [ ] I did not approve or merge this myself

Submitted by (the person or agent that wrote it, and whose account pushed it):

Checked by someone else (who, which commit, what they ran, result; "not yet" is an answer):

<!-- Sent back unread: a report for an older commit; "passed" without counts; an evidence link that doesn't open; a class A
change without the self-test; a screen change without pictures of several states; tests replaced by "CI is green". -->
