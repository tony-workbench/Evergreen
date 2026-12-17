# Working in app/

Read [README.md](README.md) here first, and the root [AGENTS.md](../AGENTS.md).

- Swift 6, SwiftUI, SwiftData, iOS 18. Views read `AppModel` and hold no rules of their own; put logic in `Model/` where a test can reach it.
- Colours, spacing and type come from `Design/Theme.swift` and the asset catalog ([design guide](../docs/design/DESIGN.md)).
- Work that waits (`await`) checks that it is still wanted before it writes: `Task.isCancelled`, `forgetGeneration` and the reading counters.
- Anything new kept about the person: lock it with `KeptFile`, give it an end date, clear it in `Model/ForgetEverything.swift`, and list it in [docs/PRIVACY.md](../docs/PRIVACY.md).
- A change to a SwiftData model needs a new schema version. `Model/Storage/Storage.swift` says how.
- Log with `Logger.failed` or `attempt`: the kind of failure, never the person's words, a key or a path.
- `Resources/Engines` and `Resources/Memory` are copies. Change the engine, build it, copy it.
- Test on a seeded launch. Never use a real account in a test or a picture.
