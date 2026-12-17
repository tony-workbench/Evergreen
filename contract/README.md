# Contract

The shapes the three engines and the app agree on, and the tests that run the engines together. [AGENTS.md](AGENTS.md) is the contract itself; read it first.

- `schemas/`: the shared values as JSON Schema.
- `fixtures/`: valid examples for three people (`sam`, `alex`, `jordan`), invalid ones named by what is wrong, the hand-offs with their results, and `swift/` (one list per type, to decode as `[Type]`).
- `src/`: `validateAs(name, value)`, the hand-off functions the app mirrors in Swift, and the shapes as JSDoc types (`types.mjs`). No dependencies.
- `tests/`: the fixtures, and one week run over the three phone bundles.

The people in the fixtures are invented, and so is all their data: names, ids, workouts, sleep, heart rates and calendars. `scripts/generate.mjs` makes them up; nothing comes from a real person.

## Format version

The shapes are at version 1. Each schema's `$id` carries it (`evergreen/v1/session.schema.json`), and a `$ref` names a file of the same version.

- An optional new field, or a new value on a list that readers already treat as open, keeps the version.
- Removing or renaming a field, making one required, or changing what a value means raises it: change `v1` to `v2` in every `$id` together, change `FORMAT` in `tests/schemas.test.mjs`, and convert what the app has already saved.
- The engines and the app ship together in one build, so the values themselves carry no version.

## Use

Needs Node.js 20 or newer. Run from `contract/`; there is nothing to install.

1. `npm test` runs every test against the committed bundles (`dist/` in each engine). After changing an engine, run `npm ci --ignore-scripts && npm run build` in its folder first.
2. A bundle that is missing is skipped and named; with `EVERGREEN_STRICT=1` it fails.
3. `npm run check` prints which globals are there and whether their results fit.
4. After changing a schema, run `npm run generate`. It rewrites `src/schemas.mjs` and `fixtures/`.

Bundles elsewhere: set `EVERGREEN_MEMORY_BUNDLE`, `EVERGREEN_RECOMMEND_BUNDLE` and `EVERGREEN_CALENDAR_BUNDLE` to the three files.

`EVERGREEN_CONTRACT` names this folder for the engines' own tests when it isn't next to them (a path, for example `EVERGREEN_CONTRACT=/path/to/contract npm test`).

In an engine's tests: `import { assertValid } from '../../contract/src/index.mjs'`.
