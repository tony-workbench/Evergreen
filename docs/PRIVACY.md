# Privacy

What Evergreen reads, keeps and sends, and how to delete it. There is no Evergreen server, account, analytics or advertising: the people who make the app receive nothing.

Last compared with the code on 2026-12-21, version 0.1.0 (2).

## Permissions

Saying no to any of them never blocks the app.

| Permission | What it is for | Without it |
| --- | --- | --- |
| Calendar, full access | Reads when you are busy and where events are; writes the "Evergreen" calendar it makes, and no other. Other events' titles are never read; it reads back the title, notes and times of the events it made, so that what you change there counts | The plan stays in the app and nothing is written |
| Apple Health, read | Workouts of the last 60 days (type, times, heart rate, distance, effort); sleep and resting heart rate of the last 28 days | Starts with general suggestions |
| Apple Health, write | Saves a finished home session as a strength workout | The app keeps the session itself |
| Location, while using the app | Rain where you are, gyms nearby, and whether you are at home | No rain check; you say yourself when you are out |
| Notifications | Reminders, rain, a meeting on a workout (without the meeting's name or time). At most six a day, none at night | You see the same when you open the app |
| Background refresh | Checks for rain, new meetings and shoes, and plans the week ahead | The checks run when you open the app |
| Google Calendar (optional) | The names of your calendars, to choose from, and when and where events are. Two read-only permissions, for the calendar list and for events | Only the iPhone's calendars count |

## What is kept, where and how long

| What | Where | How long |
| --- | --- | --- |
| Plan, answers, workout log | The app's store (`Evergreen.store`), locked with the phone | Past plan 90 days; workout log 60 days or 300 results |
| What it remembers | The app's `Memory` folder, locked, not in backups | Daily lines 28 days, weekly 12 weeks, evidence 35 days. A memory without new evidence stops counting after 35 days |
| Workouts, sleep and heart rate read from Apple Health | `health-history.json`, locked, not in backups | Replaced at each reading |
| The titles, notes and times the app last wrote on its own events | `written-events.json`, locked | While those workouts are planned |
| Workouts you deleted in the Calendar app, for "Put it back" | The app's settings | Until you answer, or until the app next opens after the workout's time is over |
| The times of meetings you kept a workout beside, and times you chose yourself, so you aren't asked again. No titles | The `Triggers` folder, locked, not in backups | The last 100, until you forget everything |
| A store that couldn't be read | Beside the store, renamed | 30 days |
| Events read from Google (times and places) | `google-events.json`, locked, not in backups | Replaced at each reading; deleted when you disconnect or forget everything |
| Where events with a typed place are | `found-places.json`, locked, not in backups | The last 200 places, until you forget everything |
| The forecast, what was notified | The `Triggers` folder, locked, not in backups | Forecast 1 hour, notifications 45 days, or until you forget everything |
| My rules, your home, switches, the planned week | The app's settings | Until changed or forgotten |
| AI keys, Google sign-in, the secret that hides memory ids | Keychain, this device only | Until you remove them |

After you forget something, only a scrambled mark of it, its type, and a forgotten day's date stay, so that it isn't learned again from the same data.

The app's log says what failed and an error code. It never holds what you typed, a key, an event or a health value.

## Delete

**Forget everything** (Ask, or What I remember; it asks first) deletes: what it remembers, the planned week, the workout log and stored workouts, past plans and answers, a half-done workout, the shoes and their advice, your last place, the places found for events, the forecast, the health history file, events read from Google, what was notified, your answers about meetings, the note of workouts deleted in the Calendar app, and any store set aside. An update that was still running can't write afterwards.

It keeps: My rules and home, your switches, the AI key and the Google sign-in (Settings removes each of those), workouts still ahead and their calendar entries. Apple Health isn't touched, and while reading it is allowed the app will read it again.

**Deleting the app** removes its files and settings. iOS keeps an app's Keychain entries, so the key and the sign-in stay there, unused, until the app is installed again; its first launch then deletes them. To be sure, remove the key and disconnect Google in Settings first. Also left: the Evergreen calendar and its events, and workouts saved to Apple Health. Delete those in the Calendar and Health apps.

## Outside services

Only these are contacted, each for one purpose. What each keeps, and for how long, is decided by its own terms and, for the AI service, by your account's settings there. Read them before you connect it.

| Service | When | What it gets |
| --- | --- | --- |
| The AI service you chose | You ask, or the week or memory is worked out | What you typed; a short table of training facts (counts, times, averages, day-level sleep and resting heart rate facts); your free hours; whether days are home, out or rest; your limits. For worn shoes, their name and distance |
| Google | You connected Google Calendar | Your sign-in on Google's page; requests for calendar names, event times, places, busy and accepted marks |
| Apple's geocoder | A home is set and an event has a typed place without a map location | That text, once |
| Open-Meteo | Rain check is on | Your location, rounded to about a kilometre |
| Apple Maps | Rain is due on an outdoor workout | The same rounded location and the word "gym" |
| openrouter.ai | You chose FAL | A request for its public model list, without your key |

Their own pages, opened on 2026-12-21:

| Service | Its privacy or data page | Kept there |
| --- | --- | --- |
| Gemini | [Usage policies](https://aistudio.google.com/docs/usage-policies) | Requests and answers 55 days, to look for abuse |
| FAL | [Data retention](https://fal.ai/docs/model-apis/data-retention) | Requests and answers 90 days, unless set otherwise |
| OpenAI | [Your data](https://developers.openai.com/api/docs/guides/your-data) | See the page |
| Claude | [Privacy policy](https://www.anthropic.com/legal/privacy) | See the page |
| OpenRouter | [Privacy policy](https://openrouter.ai/privacy) | See the page; it also passes the request to the model's maker |
| DeepSeek | [Privacy policy](https://cdn.deepseek.com/policies/en-US/deepseek-privacy-policy.html) | See the page |
| Grok | [Privacy policy](https://x.ai/legal/privacy-policy) (opens in a browser only) | See the page |
| Kimi | [Privacy policy](https://platform.kimi.ai/docs/agreement/userprivacy) | See the page |
| Qwen | [Privacy notice](https://www.alibabacloud.com/help/en/model-studio/privacy-notice) | See the page |
| GLM | [Privacy policy](https://docs.z.ai/legal-agreement/privacy-policy) | See the page |
| MiniMax | [Privacy policy](https://platform.minimax.io/protocol/privacy-policy) | See the page |
| A custom address | Whoever runs it | Read their terms before you connect |
| Google Calendar | [Google's privacy policy](https://policies.google.com/privacy) | See the page |
| Apple Maps and geocoder | [Apple Maps & privacy](https://www.apple.com/legal/privacy/data/en/apple-maps/) | See the page |
| Open-Meteo | [Terms](https://open-meteo.com/en/terms) | Server logs, which may hold the coordinates, 90 days |

Your exact home stays on the phone.

## Questions

Open an issue, without private details in it.
