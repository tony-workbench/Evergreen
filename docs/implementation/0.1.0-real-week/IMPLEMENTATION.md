# 0.1.0, a real week: how it is built

A map from what the app promises to the code that does it, for version 0.1.0 (2). The next version gets a folder of its own; this one then stays as it is.

| Promise | Where it starts | What does the work | What checks it |
| --- | --- | --- | --- |
| [Add a workout](flows/add-a-workout.md) | `Views/Today/TopSuggestionCard.swift` | `Model/WeekSuggestions.swift`, `Agent/Orchestrator.swift` | The calendar engine; the calendar is read again before writing |
| [Ask in a sentence](flows/ask-in-a-sentence.md) | `Views/Today/AskBar.swift` | `Model/AskEvergreen.swift`, `Agent/Router.swift` | The intent schema, then a preview |
| [Change by itself](flows/change-by-itself.md) | `Background/Refresh.swift` | `Background/TriggerCenter.swift`, `Agent/StandInAgent+SlotDefense.swift`, `Model/AppModel+Clashes.swift`, `Model/AppModel+CalendarEdits.swift` | Switches, a ledger of what was said |
| [A workout day](flows/workout-day.md) | `Views/Workout/WorkoutSessionView.swift` | `Model/AppModel+Workout.swift`, `Model/AppModel+HomeWeek.swift` | The recommendation engine's content check |
| [Forget](flows/forget.md) | `Views/Memory/MemoryForgetControls.swift` | `Model/ForgetEverything.swift`, the memory engine | A counter that stops late writes |

Paths are under `app/Evergreen/`. What two documents say differently is in [conflicts](conflicts.md), and how the screens compare with the design in [design parity](design-parity.md).
