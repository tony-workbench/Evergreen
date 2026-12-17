# Change by itself

Runs when the app is opened, when the calendar changes and in a background refresh.

1. Compare the plan with the Evergreen calendar and take over what the person moved, resized or deleted there. Then read the busy times. With the phone locked, stop here and try again later.
2. **A meeting on an added workout:** right after it, then right before, then shorter (15 minutes at least), within an hour before and an hour and a half after. Asked on Today and in one notification; moved only on a yes to that very time, with Undo. "Keep it" is kept for that workout and those meetings at their times.
3. **Rain** in the next 48 hours on an outdoor workout: a question with a dry time and up to three gyms. Never moved without an answer.
4. **Shoes** at 480 and 640 km: said once each.
5. **A home session's time passed** twenty minutes ago without a start, and no time was picked: plan and event go to the day's next time.

| If | Then |
| --- | --- |
| Nothing near is free | The question offers "Keep it" and "Pick another time" |
| The calendar changed between the question and the yes | Nothing moves; a new question if there is still a clash |
| The calendar couldn't be read, or an event is missing only once | Nothing is taken over |
| Night, or six notifications already | It is said at the next check |
| No network | No rain question; the last forecast counts for an hour |
| The switch is off | The check doesn't run |
| The person undid it, or put the workout there | It isn't asked about again for the same meeting |

Tests: `SlotDefenseTests`, `MeetingMoveTests`, `CalendarEditTests`, `CalendarTakeOverTests`, `TriggerCenterTests`, `HomeDayFlowTests`.
