# Working in calendar-planner/

Read [docs/PHONE.md](docs/PHONE.md) first, and the root [AGENTS.md](../AGENTS.md).

- The engine proposes; it never saves. Nothing it returns may overlap a fixed event or another workout.
- Work in local time, and test a clock change.
- A field added to the intent is also in `../contract/schemas/` and in the app's `CalendarIntent.swift`.
- `npm test`, then `npm run build`, then copy `dist/calendar-phone.js` to `../app/Evergreen/Resources/Engines/`.
