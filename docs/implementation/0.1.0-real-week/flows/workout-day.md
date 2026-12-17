# A workout day

1. The day is at home by My rules, the calendar and "I'm going out today".
2. The engine decides what the session trains and offers the open movements; the AI may choose among them; code checks the choice.
3. Reminders: the evening before, 10 minutes before, at the time, at each later time.
4. Start: each movement with its sets, a rest countdown, Too hard, Swap, Skip.
5. Finish: how it went and how sore; the day is done, a workout is saved to Apple Health, and the next session grows from it.

| If | Then |
| --- | --- |
| The AI can't be reached or picks wrong three times | The rules' own session |
| The app is closed halfway | It goes on the same day; the next day starts fresh |
| Health can't take the workout | The app keeps it and it counts |
| Offline | The page says so and works the same |
| The day is missed | Its work goes to the next day at home |

Tests: `KeyPathUITests`, `HomeDayFlowTests`, `WorkoutContentTests`, `WorkoutRemindersTests`, `recommend-agent/tests/`.
