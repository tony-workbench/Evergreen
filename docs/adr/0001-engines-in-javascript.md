# 0001. The engines are JavaScript, run inside the app

Written down 2026-12-21. In force.

## Situation

Memory, recommendations and calendar planning are mostly rules: thousands of small cases about days, loads and free time. They need many quick tests, and the calendar engine already existed in JavaScript as [Plan Calendar](https://github.com/tony-workbench/plan-calendar). The app is Swift.

## Options

1. **Rewrite all three in Swift.** One language, a debugger that reaches everywhere. Every test needs a Mac, and a working engine is written again.
2. **Run them on a server.** Easy to update. Needs a server that sees people's health facts (see [0002](0002-no-server-own-key.md)).
3. **Keep them in JavaScript** and run a bundled copy of each in JavaScriptCore, which is part of iOS.

## Decision

Option 3. Each engine builds to one file with no dependencies, no `node:` import and no network. The app calls it with values and gets values back; the shapes are in `contract/`.

## What follows

- The engines are tested in seconds on any computer with Node.js, and together in `contract/`.
- They can't reach the network: JavaScriptCore has no way to, and `OutboundHostsTests` looks for addresses in the bundles.
- A copy of each bundle sits in the app and can fall behind; `./verify.sh` compares them.
- Values cross a border as JSON, so the Swift side decodes strictly and refuses what the schema refuses (`HandOffTests`).
- A failure inside an engine shows only its name, function and code in the log.

## Look again when

An engine gets too slow on the oldest supported iPhone, or needs something only Swift can reach.
