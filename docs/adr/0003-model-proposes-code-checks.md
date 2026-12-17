# 0003. A model proposes, code checks and writes

Written down 2026-12-21. In force.

## Situation

A model reads a sentence and weighs a week well, but it can also state a number nobody measured, plan on top of a meeting, or say something is done that isn't. The app writes to a real calendar and speaks about someone's health.

## Options

1. **Let the model call tools that write.** The most flexible, and every mistake is real.
2. **Rules only.** Always safe, always the same; can't read a sentence or weigh a choice.
3. **The model proposes in a fixed shape; code checks it, sends back what is wrong, and does the writing.**

## Decision

Option 3, everywhere. The agents never call each other: `Orchestrator` passes checked values from one to the next. A refused answer goes back with its reasons a set number of times, then the rules' own answer is used. Whatever deletes or changes something for the person waits for their confirm.

## What follows

- A weaker model gives a plainer week, not an unsafe one.
- Every rule has to exist in code and in a test, not only in a prompt.
- An answer takes longer when it needs a repair, so each step has a time limit.
- When no model can be reached the rules still work, and the screen says so.
- One thing moves without asking first, by code and with a switch: a home session whose time passed. A workout under a new meeting moves only on a yes (since 2026-12-21).

## Look again when

A step's checks refuse most answers from good models: then the shape or the rule is wrong, not the model.
