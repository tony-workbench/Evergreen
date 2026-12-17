# 0004. What is learned stays on the phone, in a locked store

Written down 2026-12-21. In force.

## Situation

The plan, the workout log and the memory have to survive relaunches and updates, and they describe someone's body and days. The app also works in the background, when the phone may be locked.

## Options

1. **Settings (UserDefaults) for everything.** Simple; not made for growing data, and readable while the phone is locked.
2. **iCloud sync.** Follows the person to a new phone; health facts leave the device and conflicts need solving.
3. **SwiftData for the plan and the log, files for the memory engine,** on this phone only, locked with it.

## Decision

Option 3, with complete file protection. The memory folder and the health history are left out of backups. Small settings stay in UserDefaults, secrets in the Keychain.

## What follows

- While the phone is locked the store can't be opened. The app then works on a stand-in in memory and catches up at the unlock; a background check does less.
- "Can't be read now" and "is damaged" are kept apart. A damaged store is set aside for 30 days and the app starts a new one instead of crashing.
- A change to a saved model needs a new schema version and a step to it, and an older build can't read the newer store.
- Memory isn't restored on a new phone. It is worked out again from Apple Health in about two weeks.
- Everything kept is on one list that "Forget everything" clears (`KeptHistory`).

## Look again when

People ask for the same plan on two devices.
