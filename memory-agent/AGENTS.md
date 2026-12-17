# Working in memory-agent/

Read [docs/MEMORY-LOGIC.md](docs/MEMORY-LOGIC.md) and [docs/MEMORY-STATES.md](docs/MEMORY-STATES.md) first, and the root [AGENTS.md](../AGENTS.md).

- Facts only: a number and its window. No advice, no judgement, no label.
- Every number in a memory is in the evidence it cites. Forgetting deletes.
- The core imports no `node:` module; it runs in JavaScriptCore. A call never throws, it returns an error value.
- A changed prompt gets a new `PROMPT_VERSION` and a new row in [PROMPTS.md](../PROMPTS.md).
- `npm test`, then `npm run build`, then copy `dist/memory-phone.js` to `../app/Evergreen/Resources/Memory/`.
