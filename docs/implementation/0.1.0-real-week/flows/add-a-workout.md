# Add a workout

1. Today shows a suggestion: day, time, minutes, and what it rests on.
2. "Add to plan". The calendar is read first.
3. The calendar engine places it at that time, or the nearest free one.
4. Nothing else has to move: it is added at once. Otherwise a preview shows every change, and Confirm reads the calendar once more.
5. One event is written on the Evergreen calendar. Undo removes it.

| If | Then |
| --- | --- |
| The time has passed | A line says so. Nothing is written |
| The calendar changed after the preview | A new preview |
| Calendar access is off | It is in the app's plan only, and a notice says so |
| The calendar refuses | It is in the plan, a line says the event is missing, the next sync tries again |
| Tapped twice | The second tap finds it already answered |

Tests: `CalendarWritesTests`, `PlacementOutcomeTests`, `GroupingTests`.
