# Changelog

All notable changes to Evergreen are written here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Evergreen has no numbered releases yet, so everything not yet released is under Unreleased.

## [Unreleased]

### 2026-12-23: a day that is done stays done

#### Fixed

- **Today no longer suggests today's strength session once it is done,** on the workout page, another way, or in Apple Health. The next one comes up instead, "Add all" and Ask leave today's out, and a week planned again the same day holds none for today and doesn't count it. Asked about today, Ask says it is done. "I haven't trained yet" brings it back, also when the week was planned meanwhile. The [demo](https://tony-workbench.github.io/Evergreen/) does the same.

#### Added

- **Both short films play from the [README](README.md#films),** each with its picture and what happens in it.

#### Changed

- **What the two short films were made from** (scripts, takes, pictures) is no longer in the repository; the films are in `docs/films/`.

### 2026-12-22: a demo in the browser and a new film

#### Added

- **[Evergreen in the browser](https://tony-workbench.github.io/Evergreen/):** a meeting lands on a run and you decide; then rain, a sentence, why, what it remembers, and a day at home. It runs the app's own three engines on the page, with made-up people, no key and no server.
- **A new walkthrough film,** recorded on an iPhone, with a voice, captions and chapters. The scripts that film and render it are in `scripts/walkthrough/`.
- **For debug builds:** the seed `-uiTest landing`, where a meeting lands on the first workout added, and `-uiCalendar`, which counts the calendar as allowed.

#### Changed

- **The licence is PolyForm Strict 1.0.0** instead of MIT: you may read and run Evergreen for noncommercial purposes, but not distribute it, change it or build new works on it. The files in [NOTICE](NOTICE) stay as they were.

### 2026-12-21: what is kept, what is said, what is checked

#### Added

- **The version at the foot of Settings,** "0.1.0 (2)", so that a report can name the build.
- **"Not on Tuesday"** in a sentence: the days you rule out are kept out of the time found, and a model that picks one is sent back.
- **A second question while the first is running** replaces it. A sentence that got no answer stays in the field.
- **Text ready for translation:** the app's own words are in a string catalog; sentences written by the three engines are not yet. English is still the only language.
- **Prompts have versions** and one list, and the real-model eval says which service, model, commit and prompts it measured.
- **More checks:** lint, layout and types for the engines, the contract and the film tools; CI also builds the app and runs its unit tests on a Mac; every invalid example in the contract is refused in Swift too.
- **Documents:** privacy, requirements, acceptance, incidents, decisions, prompts, release, local development, contributing, and how to work here as an agent.

#### Changed

- **"Forget everything" forgets everything kept about you:** the workout log, past plans and answers, the shoes, the last place and the health readings in the app as well. Your rules, your key and workouts still ahead stay. An update that was still running can't write afterwards.
- **Using a stopped memory again asks first,** as stopping and forgetting already did.
- **The workout log is in the app's store,** no longer in its settings. An older log is moved over once.
- Past plans are kept for 90 days. A store that couldn't be opened is kept beside the new one for 30.
- A request to the AI is tried three times at most, with growing pauses, inside one time limit; in a background refresh it ends before iOS does.
- Before a preview is written, your calendar is read once more. If it changed, you see a new preview.
- **A meeting on a workout is a question now.** Evergreen shows the clash and the nearest free time, and moves the workout only when you say yes, on Today or in the notification. "Keep it" stands until the meeting or the workout changes. The switch in Settings now says "Ask me when a meeting lands on a workout"; if you had turned the old one off, it stays off.
- **What you change on an Evergreen event in the Calendar app counts.** A new time or length goes into your plan, a deleted event takes the workout off it with "Put it back" on Today, and a title or note you type stays. Evergreen never writes the old time back.
- Reading Google Calendar and the forecast is tried again when the trouble may pass.

#### Fixed

- A calendar entry that couldn't be written looked as if it had been. Now a line says so until it works.
- A run more than three weeks ahead, before a race, is written to the calendar once instead of at every sync.
- With the rain check off, a calendar change no longer starts one.
- Adding a workout again after Undo puts it at its suggested time, not where it was once moved.
- "Don't cancel my run" no longer previews a cancellation.
- A suggestion whose time has passed is no longer added.
- Sleep and resting heart rate no longer disappear when one reading of Apple Health fails.
- One unreadable entry in a saved list no longer loses the whole list.
- A Google calendar with more events than can be read is no longer treated as free time.
- Tapping Connect twice opens one Google sign-in, and one that ends after Disconnect connects nothing.
- An answer that comes after Cancel, after forgetting or after the AI service was changed does nothing.
- An answer cut off for its length is asked for again with more room, instead of being given up.
- "Done" about a memory is said only after the change is really there.
- A notice that couldn't be sent at night is said at the next check instead of never.

#### Removed

- `app/Evergreen-Info.plist`, which nothing used.

#### Security

- The app's store and files are locked with the phone, and memory and health files are left out of backups.
- The first launch after a new install deletes an AI key or Google sign-in that iOS kept from the deleted app.
- Google is asked for two narrower read-only permissions, the calendar list and events. A sign-in with the older one keeps working.
- A shoe name that looks like an address or an id isn't sent to the AI, and the log never quotes an answer or an error's text.

### Earlier in this version

The exercise rules: planning from your own rules, training at home with a guided workout page, and reminders until it is done.

### Added

- **Any AI service.** Settings and the first setup let you pick Gemini, FAL, OpenAI, Claude, OpenRouter, DeepSeek, Grok, Kimi, Qwen, GLM, MiniMax or your own https address, and any model it offers, from a list with a search. One button checks the key and the model before anything changes. Each service keeps its own key, which is only ever sent to that service.
- **A mixed week in the tour:** its example week shows different kinds of workouts, and each tap on a day tries the next kind.
- **My rules** in Settings: rest weekdays, the hours you can train, the shortest and longest session, the equipment you have, movements to leave out, and a home place. A profile made elsewhere can be imported once.
- **Days at home, out or rest.** Each day is sorted from your rules and your calendar: an event somewhere other than home (all-day and several-day events included) makes a day out, and so does "I’m going out today" on Today. A rest weekday or a day out gets no session; every day at home gets one.
- **A workout page for a day at home.** Each movement in words, its sets and reps, a rest countdown, and Too hard, Swap and Skip. A new movement asks you to try one rep first. The first session with a backpack movement finds its weight, said as litres of water: there Too hard takes off 1 kg and Too easy adds 2 kg; afterwards Too easy is gone and the weight goes up by itself. Finishing asks how it went and how sore you are, and saves a strength workout to Apple Health.
- **Movements picked by AI**, under code checks: the AI may choose a day's movements from the app's library; code checks equipment, the leave-out list, the session's length, sets and rest days before anything is shown, and falls back to the rules' own session when the AI's choice doesn't pass. Such a session is marked "Movements picked by AI".
- **Progression in steps:** more reps, then slower (2 seconds longer on the way down), then 1 kg more in a backpack (up to 12 kg, with how many litres of water to carry), then the harder movement. A movement you can't do yet is replaced by the easier one in its chain until you say you can.
- **Movement pictures** on the workout page for twelve movements, those of a first three-day week at home with or without a backpack: the start on the left, the end on the right, the working muscles in green. How they are made is in [docs/movement-pictures.md](docs/movement-pictures.md).
- **A lighter week:** after four full weeks, the fifth has one set fewer of everything.
- **The week as a table,** kept day by day for the seven days from today (on Sunday, to the next Sunday). A missed day's work passes to the next day at home. Pick one time for a day there, see the later times and what each day holds, and take back a skip or an "already done".
- **Reminders on a day at home:** the evening before (with "Only at …" times and "I’m going out tomorrow"), 10 minutes before, at the time and at each later time; on the evening before a day out, "Tomorrow you’re out" with "I’m home tomorrow". "Later today", "Already done", "I did it another way" and "Skip today" with a reason. Settings has "Keep reminding me until I’ve trained" and "Always ask me to pick one time".
- **"Your week ahead"** every Sunday at 20:00 while you plan by your rules; the next week is worked out in the background when the system allows, and a phone that was locked then catches up as soon as it is unlocked.
- **Short breaks when rain keeps you in:** two or three six-minute breaks on a rainy afternoon at home, clear of your calendar.
- **A memory of where you train:** "You train at home, without gym equipment." when eight weeks of Health workouts hold none of a gym-equipment type.
- **Offline states:** the workout page and the week table say when the phone is offline and keep working from what is on the phone; the week table reloads by itself once back online.
- **UI tests** (`EvergreenUITests`): the key path on a day at home, every permission row, a reminder opening the right page, offline then online, Reduce Motion, and accessibility audits in light and dark and at the largest text size.
- **One-command check:** `./verify.sh` runs the engines' and contract's tests and the home-week eval, checks the README's numbers against the eval, and scans for keys; CI runs it on every push.
- **What a workout holds, on Today:** a strength workout at home shows its movements' pictures with their sets and reps; a tap opens the whole list.
- **Your own events in the week picture,** as grey bars at their hours. When the iPhone's calendar holds nothing, Today says so.
- **The first setup is shown once.** Closing the app halfway goes on from the same page, and it never comes back once done, also when the saved plan couldn't be opened and a new one began.
- **Google Calendar, connected in the app:** sign in on Google's own page from the first setup, Settings or Today, and workouts keep clear of those events too. Evergreen asks only when and where events are, never their titles, and changes nothing in Google. The sign-in is kept in the Keychain; Disconnect forgets it here and ends it at Google, or says where to when offline.
- **A sentence about a suggestion:** "Move tomorrow's workout to 4 PM" and "I can't train tomorrow" work on a workout Today suggests, before it is added. After a skip, the preview says which workout comes next. The day's reminders follow a confirmed move or skip.
- **"This weekend"** and other spans of days in a sentence: the time found is on one of those days.

### Changed

- **Connecting an AI:** one button opens the page where the chosen service gives out keys, in place of written steps. The key's row says how the key is kept, and a pasted key is cleared from the clipboard once it is saved.
- When the time you ask for is taken, the next one offered is later, never earlier that day.
- A time Evergreen picks by itself stays inside the hours in My rules. A time you name is kept as said, also near a meal.
- "My knee hurts when I squat" gets an answer: see a professional, which coming workout has a movement like it, and where to leave it out.
- What I remember says how little or how much you train in plain words ("You haven't trained this week yet.").
- Settings no longer lists AI calls, tokens and recent events.
- The plan's rows use the whole width, and the workout the scene shows isn't listed again under it.
- **A new look.** The top of Today is a scene that follows the workout on it: a morning, noon, evening or rainy sky, with the green pine buddy standing out on blue, golden, violet or grey hills, and the same scene at night in dark mode. Coral is what you tap, green is the buddy and what is done. The days you plan become small pictures of their sky, the week table shows each day's, and the workout page leads with the movement's picture.
- **A clearer first open.** Four pages that each say one thing in plain words and play one enlarged example you can tap and try, turned with Next and Back instead of by themselves. The setup pages say how many steps there are and why each question is asked.
- A session holds 4 to 5 movements and never runs past its length; the week aims for 8 to 10 sets for each main movement pattern and never goes over 10.
- The harder movement no longer waits for 12 kg in the backpack; the slow step starts and ends after two sessions in a row at the top of the range; a session marked "Too hard" doesn't count towards moving on.
- With no time picked, a time that passes without a start moves the session to the day's next time, on the plan and the calendar, as the "Moved to …" reminder says.
- Every notification the app sends shares one limit of six a day, the 30-minute reminders of other workouts included, and none comes from 22:00 until 09:00 (or from your own earlier start).
- The last reminder of the day has Start, Already done, "Skip today: I’m out" and "Skip today: not feeling well"; "Not today" is on Today.
- "Swap" only offers movements that are open to you.
- During the day, a calendar change works the week out again and asks the AI again only for the days that changed.
- The training-place memory counts indoor rowing, indoor cycling and indoor climbing as gym workouts, and needs no minimum length of history.
- Main buttons on a day at home are 56 pt and pinned at the bottom; button words wrap at large text sizes; secondary buttons have an outline you can see.
- My rules says what is wrong as soon as an answer doesn't make sense.

### Removed

- **Earned screen time:** workouts no longer unlock apps, and the first-setup page no longer asks for Screen Time.

### Fixed

- Two plan changes close together no longer leave the earlier workout's reminder behind.
- "Not now" on a rain card stays put away when a rain check was still running.
- A burst of calendar changes starts one rain check, not one for each change.
- A day the month doesn't have ("the 31st" in November) is no longer read as the first of the next month.
- The week table no longer says "No workout" under a day already marked Rest or Out, and Why no longer repeats "Apple Health" under each line.
- With Gemini models, the AI makes the daily memory update again. Google had been turning the request down, so the phone's own rules made it instead. Such a refusal is no longer reported as a refused key, and the request is sent once more in a form the model takes.
- The week on Today is planned for all seven days it draws, not only up to Sunday.
- A workout missed on the last day at home of a week opens the next week.
- The key field keeps its words whole at the largest text sizes.
- An activity's name too wide for its day in the week picture is shown as its symbol instead of being cut off; in Settings, a long value goes under its name.
- With running shoes on the log, the daily memory update was turned down and nothing was remembered: suggestions had no "as usual", and Why said they came from a general rule. The shoes now go in the form the engine takes, under any name.
- "What I remember" shows one line with its days for the same workout on several days from the first launch, instead of a line for each day; the shoes are said in words; "What I noticed" says how many days a week.
- A suggestion added to the plan no longer calls itself the longest of the week when it isn't.
- My rules and This week use the app's own surface and card colours in light and dark.
- At the largest text sizes the day letters and the send arrow stay inside their circles.
- With larger text, the weekday buttons in My rules go on two rows or more, so a day's name is never broken in two.
- My rules says that the latest start is before the first hour right under the two times, where it can be seen with larger text too.
- In dark mode a switch that is on shows its knob, the send button can be seen before anything is typed, and a main button that isn't ready yet is an outline instead of a faded fill. Words in empty fields and the Paste button with nothing copied can be read too. The weekday buttons in My rules have an outline in both modes.
- The lighter week came every week from the sixth week on; now four full weeks start counting again after each lighter one.
- A picked reminder time kept by an earlier build is carried over instead of lost.
- A workout Apple Health couldn't save still counts towards the week.
- Tapping Start on a reminder for another day opens the week table on that day instead of doing nothing.
- "I’m home tomorrow" pressed on the lock screen takes effect at once.

### Security

- An AI service's own error message is no longer written to the phone's log, only the kind of failure.
- The privacy manifest declares the file-timestamp API the memory files use.
- `./verify.sh` also checks that the app ships the engines' own builds, and its secret scan knows Google client ids and FAL keys.
- A notification about a meeting on a workout says neither its title nor its time, so nothing from your calendar shows on the lock screen.
- The location prompt says every use: the forecast and nearby gyms with a location rounded to about a kilometre, and setting home and telling when you're far from it, with home kept on the phone.
- The privacy manifest declares what leaves the phone: health and fitness summaries and what you type to the AI service you chose, an event's typed place to Apple's geocoder, and a location rounded to about a kilometre to Open-Meteo (and to Apple Maps to find gyms when rain is due). None of it is used for tracking.
