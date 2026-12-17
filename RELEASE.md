# Release

Evergreen has no release in the App Store or TestFlight and no tag yet. A build gets to a phone from Xcode ([LOCAL_DEV.md](LOCAL_DEV.md#on-a-real-iphone)). These are the rules for any build that someone other than its maker will use.

## The numbers

| Setting | Now | Goes up |
| --- | --- | --- |
| `CURRENT_PROJECT_VERSION` (build) | 2 | By one, for **every** build given to anyone. Never used twice, never lowered |
| `MARKETING_VERSION` (version) | 0.1.0 | When what a person sees changes. The third number for fixes, the second for features |

Both are in the app target's Debug and Release settings in `app/Evergreen.xcodeproj`; change both. Settings shows them at its foot as "0.1.0 (2)". That line, read on the phone, says which build is installed; a file name or a memory doesn't.

## Before

1. The owner has said yes to this build, and from which branch. Build from that commit, with nothing uncommitted.
2. Raise the build number, and the version when it applies. Move CHANGELOG.md's "Unreleased" under the version and the date.
3. Run `./verify.sh --app`, and one key path of the UI tests. Write down the counts and the commit.
4. If a prompt changed, run its section of the real-model eval (a paid call: ask first) and update [PROMPTS.md](PROMPTS.md).
5. Go through [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) on a real iPhone: at least the core promises and what this version changed. Install over the build people have now, not on a clean phone, so an older store is opened.
6. **Privacy.** Compare [docs/PRIVACY.md](docs/PRIVACY.md) with this build: the permission texts (the project's `INFOPLIST_KEY_...` settings and `app/Info.plist`), `PrivacyInfo.xcprivacy`, the addresses in `OutboundHostsTests`, what is kept and for how long, and each outside service's current terms.
7. Test the **Release** configuration: no debug launch argument may work, and motion is looked at there too.

## Give it out

1. Install, open, and read the version and build at the foot of Settings.
2. Tag that commit `v<version>-<build>` (for example `v0.1.0-3`) once the owner agrees. A tag is never moved; a mistake gets the next build number.
3. Write down in the pull request or the tag's text: commit, build, checks with counts, what was tried on which phone, and what is known to be wrong.

## Going back

- Build the last good tag's code again with a **new, higher** build number, and install it over the bad one.
- Its data: the store, memory and settings stay on the phone. A build that changed the saved shape can't simply be undone: an older build can't open the newer store, sets it aside for 30 days and starts afresh. So a build with a new store version says so in its pull request, and its way back is a fix forward.
- What isn't undone by going back: events already on the calendar and workouts already in Apple Health.
- A problem with a key or private data: tell the people who have the build first, and say which key to replace.
