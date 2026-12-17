# Working in recommend-agent/

Read [docs/HOME.md](docs/HOME.md) and [docs/PHONE.md](docs/PHONE.md) first, and the root [AGENTS.md](../AGENTS.md).

- Code decides limits, sets, rest and progression. A model may only choose among what the code offers.
- The same input gives the same week: no clock, no random number, no network.
- A changed rule needs a test that fails without it, and `npm run eval:home`. The README's table must match that eval; never edit the baseline to pass.
- `npm test`, then `npm run build`, then copy `dist/recommend-phone.js` to `../app/Evergreen/Resources/Engines/`.
