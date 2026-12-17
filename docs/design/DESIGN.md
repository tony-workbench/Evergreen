---
name: Evergreen
version: 1.0.0
updated: 2026-12-21
description: "Training that grows with you: an encouraging coach under the sky of your next workout. Colour comes from the hour; ink says it, coral is what you tap, green is the pine buddy."
colors:
  surface: "#FFFFFF"
  card: "#F3F5F9"
  text: "#1A2238"
  text-muted: "#565E75"
  accent: "#C03F28"
  action: "#C03F28"
  on-accent: "#FFFFFF"
  rule: "#E1E5ED"
  success: "#2A7550"
  planned: "#A8446F"
  panel: "#DDF0FA"
  warning: "#8A5A00"
  switch-on: "#2F7A5E"
  control-border: "{colors.text-muted}"
  dark-surface: "#12172B"
  dark-card: "#1D2440"
  dark-text: "#F2F4FA"
  dark-text-muted: "#B4BBD0"
  dark-accent: "#FF9A7F"
  dark-action: "#C9472E"
  dark-on-accent: "#FFFFFF"
  dark-rule: "#323A59"
  dark-success: "#6FCF9C"
  dark-planned: "#B34C78"
  dark-panel: "#26365A"
  dark-warning: "#E8B04A"
  dark-switch-on: "#35906F"
typography:
  display:
    fontFamily: SF Pro Rounded (General Sans when a builder adds its file)
    fontWeight: 700
    letterSpacing: "{type.agent-tracking}"
  body:
    fontFamily: SF Pro
    fontSize: 17pt (Dynamic Type .body)
    lineHeight: 22pt
  label:
    fontFamily: SF Pro
    fontSize: 13pt (Dynamic Type .footnote)
  mono:
    fontFamily: SF Pro (tabular digits)
type:
  hero-title-size: 34
  page-title-size: 30
  scene-question-size: 30
  question-title-size: 22
  big-number-size: 64
  statement-size: 56
  agent-tracking: -0.01
  smallest-word-scale: 0.7
rounded:
  mark: 4
  small: 8
  block: 10
  button: 14
  card: 20
spacing:
  xxs: 2
  xs: 4
  sm: 8
  md: 16
  lg: 24
  xl: 32
sizes:
  border-width: 1
  dash-length: 4
  dash-gap: 3
  summary-row-height: 36
opacity:
  pressed-opacity: 0.6
  pressed-filled-opacity: 0.8
  dimmed-opacity: 0.4
  faint-opacity: 0.5
motion:
  change-seconds: 0.25
components:
  button-primary:
    backgroundColor: "{colors.action}"
    textColor: "{colors.on-accent}"
    rounded: "{rounded.button}"
  button-ghost:
    borderColor: "{colors.text-muted}"
    textColor: "{colors.text}"
    rounded: "{rounded.button}"
  button-text:
    textColor: "{colors.accent}"
  badge:
    borderColor: "{colors.text}"
    textColor: "{colors.text}"
    rounded: "{rounded.small}"
---

# Evergreen

Version 1.0.0, last updated 2026-12-21. The front matter above holds every token under the name it has in `app/Evergreen/Design/Theme.swift`, in kebab case (`rounded.small` is `radiusSmall`); a dark colour has the prefix `dark-`. `node app/scripts/check-design-tokens.mjs` compares the two and the colour sets. To see the parts drawn, open `app/Evergreen/Views/Debug/DesignGallery.swift` in Xcode's preview, or launch a debug build with `-uiTest home -uiScreen gallery`.

**Where a number lives.** A number that decides how something looks always has a name. If a token fits, use the token. A value used twice for the same job becomes a token: add it to `Theme.swift` and to the front matter together. The pace of moving things is shared the same way: how often the buddy is drawn and the timings the tour's examples have in common are in `Motion.swift`, and a motion of the buddy keeps its length with the motion (`BuddyWave`, `CelebratingBuddy`). A true one-off is a private constant beside the view that uses it, with a short comment on what it is and why it stays there (the hour grid's measures in `WeekCalendar.swift`). Two parts that happen to share a number but not a job keep their own names. Zero, one, a half and "twice" need no name. In a drawing (`PineBuddy`, `Sky`) the coordinates are the drawing, on the grid the file names; its line widths, opacities and timings still have names.

## Overview

**Creative North Star:** Training that grows with you. Evergreen is an encouraging coach that shows its reasoning: every workout says why it was picked, from Apple Health data (runs, heart rate, training load) and the open time on the calendar ("Easy pace. Your training load is up 18%, so this one stays light."). Its work is recognizable at a glance because it alone speaks in the display face, on the sky.
**Product context:** a native iPhone app that plans a person's workouts around their real week, for people who want to train a bit more than they do now. It runs on the phone with the person's own AI key. Peers are Google Health Coach, Apple Workout Buddy, Fitbod, WHOOP and Oura.
**Mode per surface:** Operate for every screen (onboarding, Today).
**Reference sites:** Oura's 2025 "Today" redesign (one daily focus), WHOOP's one-screen home, Gentler Streak (Apple Design Award 2024, humane fitness).
**Key characteristics:**
- the agent's latest action is the only card on screen
- a headline in the display face on a sky appears only for what the agent says or did
- progress is a sentence, never a ring or dense chart (a dot strip of days and the week picture are the only pictures of data; the sky is a picture of when)
- encouraging at the miss: a muted "Next time", never red, guilt or a minus number
- every workout carries its reason, citing the health data or calendar time behind it
- one character: the pine buddy, a round, friendly pine with dot eyes, rosy cheeks and coral running shoes. It is the guide: it waves on the tour's first screen and cheers on its last, stands beside what Evergreen noticed, and lives on the hills of every scene (it waves when Today opens, cheers when a workout is done or added, walks while something is being worked out, and stands on the week table and the workout's last page). It has three motions, wave, walk and celebrate, and carries nothing: no props are drawn or attached to it. The tour's examples are the app's own pieces, not illustrations. Its leaf green, blush and shoe coral are decoration only, never text or UI color

## Colors

**Strategy:** Colour from the hour. Every hero on Today stands on a flat scene of sky, sun and hills that follows the workout it is about: morning (4 to 10, pale blue into peach over periwinkle hills), noon (10 to 4, clear blue with a yellow sun over wheat fields), evening (lilac into coral over violet hills) and rain (grey-blue with a cloud over slate hills). The ground is never green: the buddy is the only green thing in the picture, so it stands out. So the screen changes with the week, and the colour says something before a word is read.
**Jobs, one each:** ink (text) for every word and headline; coral (accent, action) for what can be tapped, filled only on the one main button. Every text button is coral, with three exceptions: words on a sky and in a sheet’s top bar are ink, since coral is too close to what is behind them, and a button that deletes is in the warning colour; green for the pine buddy, a switch that is on and "done"; plum (planned) for a workout on the hour-by-hour calendar; the neutrals are cool, never tinted green. Chosen days (day dots, rest days) are ink.
**Light or dark:** follows the phone. Dark mode is the same scene at night, not an inversion: deep blue skies, the sun as a low moon, indigo hills, and the buddy's arms and legs in pale mint so they stand out. The headline always sits on the sky's first colour, at least 7:1 in both modes (`ColourContrastTests`).
Warning marks what the person should know about or act on (a problem with an answer or a save, a destructive choice, a strong soreness note); the offline line is a muted footnote with a crossed-out Wi-Fi symbol, not a warning. Every text pair is 4.5:1 or better.

## Typography

The agent's voice is SF Rounded Bold, which matches the buddy's round lines: first-person headlines ("Saved your workout", "Time for new running shoes?"), Today's statement and the onboarding titles only, 1% tighter than the font's own spacing. SF Pro with Dynamic Type handles everything else: this is a native app, and SF Pro gives Dynamic Type, accessibility and tabular numbers for free. The smallest text is Caption 2 (11pt), in the week calendar's grid.

A builder can give the voice another font: General Sans Semibold (Fontshare, ITF Free Font License). Its file is not in the repository and the app doesn't need it. Add `GeneralSans-Semibold.otf` to `app/Evergreen/Resources/Fonts/` (make the folder) and it is registered at launch and used in place of SF Rounded Bold, scaled the same way.

## Layout

iPhone portrait only. Single column on an 8pt grid with half steps of 2 and 4, 16pt side margins, 24pt between sections, generous white space. One text hierarchy: title, body, muted footnote; numbers are tabular everywhere. Onboarding: the tour (four pages) → Permissions (three Allow rows on one page: Calendar, Health, Notifications) → How do you train? → What I noticed (worked out on the phone, no key needed) → Connect your AI ("Connect your key and I’ll plan your week."; "Not now" is allowed) → Today, with the first week being planned. Today: date → the hero (the top suggestion and why) → the buddy and the week picture → the other suggestions → the sessions on the plan, one row each → a quiet "What I remember" link → "Ask Evergreen" pinned at the bottom; a gear at the top right opens Settings. Sheets (week plan, Why, What I remember) use the same column: a footnote label, then rows under hairlines.

## Elevation & Depth

Nothing is elevated. A scene is flat bands of colour; there are no shadows or gradients. Rows sit flat on the surface, separated by hairlines (`RuleLine`, 1pt).

## Shapes

20pt continuous radius on a scene inside a page, 14pt on buttons, 10pt on the week's blocks, 8pt on badges, 4pt on the small bars and marks inside a picture of the week. A movement's picture has a hairline around it, so a pale one still has an edge. Rows have no radius.

## Components

- **Scene (`SceneHero`):** one headline on the sky, a drawn strip 190pt tall under it (133pt when a lot follows), the buddy standing on the hills, and under the picture what answers the headline, with no card around it. On Today the sky goes on behind the status bar. At the accessibility text sizes the picture is a quarter lower and the main button takes a row of its own, so its words stay on one line. Every hero on Today uses it.
- **What the agent did (hero):** verb as the headline, on the sky of the new time · struck-through before → after · one-line reason · one muted line (what it keeps, or the terms) · Undo + Pick another time. VoiceOver reads it as one sentence.
- **Worn shoes (hero):** at 640 km on the pair: "Time for new running shoes?" as the headline · up to four lines, one shoe each as "Name: why", chosen for the distance on the pair, the usual week and the longest recent run (a line with a web address, a price or a health claim is not shown) · the pages the search returned, each as its site name with "Open the page" (Safari inside the app; https only; with no results, no button) · "I have new shoes" (primary; starts the new pair at zero) and "Not now". Evergreen never orders or pays, and shows no prices.
- **Plan row:** day (with a "Moved" badge when the agent moved it) · activity and length · time on the right. No radius, 16pt above and below, 1pt rules between.
- **Tour:** four pages, each one thing Evergreen does, said in at most nine words on its own sky with the buddy ("I plan your workouts around your week.", "Meeting on your run? I suggest another time.", "Rain on the way? I ask you first.", "Not a good time? Tap “Not now”."), one body line on what that means for the person, and one example on a card-coloured block. The example is one of the app's own pieces, enlarged, never a whole screen scaled down: the week with grey calendar blocks and three runs dropping into the gaps; an evening where "Team sync" lands on the 6 PM run, "Move to 7 PM" is tapped and it slides there; a rainy 7 AM run where "Move" is tapped and it becomes 2 PM, dry; a 6 AM run where "Not now" is tapped and the next is at 12 PM. It plays once by itself and stays on its last picture, as the buddy stays in its last pose; nothing jumps back to the start. Then it is the person's to try: a tap on a day puts a run in its free time or takes it out, "Add a meeting" moves the run and "Undo" puts it back, each answer to the rain and to the 6 AM run shows its own result, and the buddy hops when tapped. A muted line with a hand says so ("Tap a day to add a run"). The answers are outlines that turn ink, so "Next" stays the one filled button. Each page opens alive: on the first the buddy walks in, the sun comes up from behind the hills, rain keeps falling, and the buddy reacts each time the example has played. Under Reduce Motion every page shows its last picture. The person turns the pages: Next (filled, full width), Back, Skip or a swipe; nothing moves on by itself. The last button is "Set up my plan".
- **Setup pages:** after the tour, with "Step 1 of 4" and one bar a step on top (3 when a key is already on the phone). Each title is a question or says what the page is for, with one line on why: "What may I use to plan your week?" (three permissions, each with what it gives the person), "How do you train?", "What I noticed", "Connect your AI".
- **What I noticed:** centred on the screen: the buddy (148pt) beside the last 4 weeks as rows of dots (a full dot for a day with a workout, green on the usual days) that draw in column by column, a one-line legend ("Your last 4 weeks: each dot is a day you worked out, and your usual days are green."), then at most three lines of 8 words or fewer, then "See my week".
- **Next workout (hero on a quiet day):** "Run tomorrow at 8:30 AM" as the headline · minutes · one plain reason.
- **Suggestion lines:** under the picture, only when the week holds two or more different things (when every suggestion is the same session on different days, the picture and "Add all" already say it). Like sessions on different days are ONE line with day dots and one "Add 5" ("Your usual 7 AM run, 40 minutes." + M T W T F); a session that really differs has its own line with "Add". Press and hold for "Not now". A "not now" that rejected a usual time leaves one quiet line with Undo. "Longest", "shortest" and "easiest" are said only when this week's numbers bear them out.
- **Day dots:** seven circles from 24pt, growing with the text, lettered M to S; a marked day is filled ink with a light letter, the others faint. Where a day can be tapped, each has a 44pt square of its own; the week takes two rows where seven don’t fit.
- **Meeting on a workout (hero, before rain):** "A meeting lands on your run tomorrow. Move it to 7:45 AM?" as the headline, on the sky of the workout's time · one muted line with the two times · "Move" (primary, full width, only when a time near it is free), "Keep it" and "Pick another time" as ghost buttons, side by side or stacked when they don't fit. When the calendar changed before the tap, a warning line says that nothing moved, with "OK". A workout deleted in the Calendar app leaves one line on Today with "Put it back" and "OK".
- **Rain (hero):** when rain is due on an outdoor workout in the next two days: "Rain at 7 tomorrow. Move to 12 PM, or go indoors?" as the headline, on the rain sky · one muted line ("85% chance of rain during your run.") · "Move" (primary, full width; the dry time goes through the calendar engine, and a plain move is done at once), "Indoors" (opens up to three gyms nearby, each with its distance and "Open in Maps"; no prices, nothing to buy) and "Keep" (leaves it and doesn't ask again).
- **Calendar preview (hero):** when a session can't simply be added, or a request was typed ("Find me 30 minutes to walk tomorrow evening"): ONE headline as the headline: the block itself ("Walk · Sunday 5–5:30 PM"), or the engine's question · its reason below · any other blocks that move, each with a "Moved" badge · "Confirm" (primary) and "Not now", or the question's answers as ghost buttons · one muted line: nothing is on the calendar until Confirm.
- **Grouped lists (My rules, This week):** the system list on the surface colour, its groups on the card colour, in both modes.
- **Week calendar:** under the scene, in place of the week picture while a calendar preview waits: seven day columns over only the hours in use, an hour either side and six at least, 44pt an hour with a line and a label each hour. Today's column is tinted. Busy time on the person's other calendars is a grey block with no title; planned workouts are filled plum, as tall as their minutes and 24pt at least, labelled "Run 7:00" when the block is 48pt wide or more and carrying no words when it is narrower (colour and place say it; the wide day of a preview says the rest); proposed blocks are dashed plum outlines. In the compact week a moved one says "Moved" under its name; on a preview the scene above carries the "Moved" badge and the block keeps its room for the time. Dragging a dashed block or a planned workout up or down, snapped to 15 minutes, asks the calendar engine for that time and shows the preview; nothing is written by a drag.
- **Today, top to bottom:** the scene with one large statement (the top suggestion, or the next workout), its answer, the week's sentence over the week picture, at most one short list (like suggestions grouped, then what was added, without the workout the scene already shows), and "Ask Evergreen" pinned at the bottom. No labels above blocks: size and position do the structuring. When the agent is asking something (a calendar preview, rain, worn shoes, the answer to a question, the missing key), that takes the scene instead. A strength workout at home shows what it holds: its movements’ pictures side by side with their sets and reps, and a tap opens the whole list. A line over them says how many there are ("5 movements"), and the last card in view is cut by the edge, so it is clear that there is more. A calendar that is off, or on and empty, is one muted footnote with a text button ("Turn on"; "Connect" and "Not now"), never a block of its own.
- **The statement:** nothing is on the plan until the person adds it, so the first thing on Today is what Evergreen suggests, as a sentence in the display face at Large Title size: "Run, Monday at 7 AM." (always with AM or PM, and the weekday read in the same calendar as the week picture) Under it one body line that says each thing once ("40 minutes, as usual."; a reason that only repeats the statement becomes "as usual"), a chip only for what the sentence doesn't say, then the screen's one primary button, "Add to plan", with "Not now" and "Why" as text buttons beside it. Adding is one tap when the calendar engine places it with nothing to ask: "Added" with Undo for four seconds, and the buddy cheers. The top suggestion is the open one resting on the most remembered rows, then the soonest. Under two weeks of data one muted line sits above it; with nothing to suggest it is the next workout; while planning, the skeleton with the buddy and "Planning your week…", and after six seconds one calm line, "Still planning…". The week is shown as soon as it is planned; the day's memory update runs behind it and the week changes only if what is remembered changed.
- **Basis chip:** a small muted icon (heart = Apple Health, calendar = Calendar) and one fact, in a 1pt rule box. A chip appears only when it adds what the sentence doesn't already say: a number ("This week’s training is 14% above your usual.") or a calendar gap ("Between your 9 AM and 1 PM meetings"). A usual time is never a chip under a sentence that says "as usual". The Why sheet still lists every basis.
- **Why this (sheet):** each basis in full under a 1pt rule: source, the fact, one muted line (since when and in how many of the last weeks it was seen; for the calendar, when the person is busy before and after), and for a remembered row "Not true for me". That rejects the row, plans the week again, and leaves one quiet line on Today, "Got it. I won’t use Sunday 8 AM runs, and planned your week again." with Undo.
- **The week picture:** seven days side by side under the week's sentence, today first with a heavier baseline. The sentence counts the solid blocks and nothing else ("This week: 1 planned, 0 done. Let’s grow."; the dashed ones are counted by "Add all"). The letters, the blocks and that count all start from today, read in the same calendar. A session the person added is a small picture: its hour's sky over a hill that carries the words, with a check when done and plain grey when missed; a suggested one is a dashed frame with a coral plus. A block carries the activity word only ("Run"); the time most blocks share is said once under the picture ("All at 7 AM", "Most at 7 AM"), and a block shows its own time only when it differs. A name too wide for its day becomes the activity’s symbol, never a cut word. Under the blocks, each day’s events on the person’s own calendars are grey bars at their hours (7:00 to 22:00), with no titles, named once as "Your calendar". Tapping a dashed block adds it; press and hold for "Not now" and "Why". "Add all 6" in coral sits under it on the right. While a calendar preview waits, the picture becomes the hour calendar: the day the preview is about takes 60% of the width with its block labelled in full ("Run 1:00–1:40 PM") and draggable, the workout's present place stays behind it as a faint dotted outline, and the other days are narrow.
- **What I remember:** "Is this right?" first, when rows are waiting (the sentence, "No", "Yes"). "Your routine" (Title 3): one line per pattern with day dots ("You usually run at 7 AM." + S M T W T F S; tapping a marked day stops that day alone), then sentences only for what is not a pattern, each with a quiet "Stop". How much the person trains is said once: workouts a week, the count by activity and the last weeks' counts become one sentence ("You do about 7 workouts a week, all of them running."), whose Stop stops every line behind it. "Your body": with two or more of sleep, resting heart rate and training, figures side by side (the value in Title 3 over one muted line, "Sleep a night, usually 7.2 h"; press and hold one to stop using it); a lone one is its plain sentence with "Stop" ("This week’s training is about your usual."). The shoe question, when it is due, sits below what is remembered, never above it. Before there is anything to remember, "What will show up here" lists the three things that will (the usual days and times, a normal week, sleep and recovery), so the sheet has no empty half, and a group with nothing in it is left out rather than said twice. Then "Stopped" with Restore; two rows that are each one action, "Forget a day" with the day picked beside it and "Forget everything"; and "See exactly what is sent". Forgetting a day or everything asks first in the system's dialog: "Forget" in the destructive role, and "Keep" as the default; the question says that it can’t be undone and what stays.
- **Connect your AI (onboarding):** the last step, which can be put off with "Not now": the title, one line ("It works out your plan."), the AI service block from Settings, and one button to the page where the chosen service gives out keys ("Get a FAL key", in Safari inside the app). A custom address has no such page and no button. Until a key is connected Today's hero is one calm card, "Connect your AI key to get your plan" with Connect, and asking and suggestions are off; the week and What I remember stay.
- **Settings:** a quiet gear at the top right of Today opens one screen of sections, each a small muted title over a ruled block. "Your memory": one row to What I remember, with "2 to review" in accent when rows are waiting. "AI service": one muted line ("Evergreen talks only to the AI service you choose, with your key."); Service, a menu; Address, only for Custom; Model, a row that opens the service's whole list with a search, where a name that isn't listed can be typed and used; the key as a secure field with the system's Paste button, whose placeholder says "Saved, key ending …a1b2" once there is one, and under it, with a lock, "Encrypted on this iPhone, and cleared from your clipboard once it’s saved."; ONE ghost button "Check connection & save" with the result below it in the success or warning colour ("Connected and saved. Evergreen now uses google/gemini-4-hydrogen from FAL." / "Connection failed: FAL didn’t accept that key…"); "Remove key". Nothing picked here is used before the check passes: until then one muted line says which service is still in use. "What I use": Apple Health, Calendar, Location, Notifications, each with "Allowed" or "Off" and "Open Settings", and one muted line on what it is for; exactly what leaves the phone is one tap away under "What leaves this phone". "Automatic": seven switches (daily memory update, weekly suggestions, rain check, shoe mileage check, ask me when a meeting lands on a workout, keep reminding me until I’ve trained, always ask me to pick one time), each with a one-line hint; off stops that work. "Your data": "Forget everything" in the warning colour, after a confirmation whose default is "Keep". The version and build are the last line. Type is the one scale: muted footnote for section titles and hints, body for rows and values, semibold footnote for a state or a quiet action.
- **Ask Evergreen:** one field pinned to the bottom of Today under a 1pt rule, with a round ink send button. Its placeholder goes through three examples ("Find me 45 minutes to run tonight…", "Move Sunday’s run to the afternoon…", "What do you remember about me…"). The answer takes the scene: the agent that answered as the headline ("Calendar", "Plan", "Memory"), the answer in body text, and Done. While it works the buddy walks under "Working on it…". A second question can be sent while the first is being worked out, and takes its place. A failure is one plain sentence, never mentions the key, and puts the question back in the field.
- **Words:** nothing the person reads says planner, memory agent, load cap, readiness or a file name. Reasons and the week's summary from the engines are rewritten in plain words (`PlainWords`).
- **Why:** each step of the trail is a footnote label under a 1pt rule, then body text. No timeline marks, no boxes around passages.
- **Buttons:** one filled button a screen: when today's workout is waiting to start, its pinned "Start" is the filled one and the scene's own answers are outlines. Primary = solid coral with white words, ghost = a 1pt outline in the muted text colour (at least 3:1 against the surface and cards in both modes; the rule colour is only for lines between rows); both 48pt tall, and their words wrap at large text sizes instead of running out of the button. The main buttons of a day at home (Today's "Start today's workout", "Done with this set" and the other main buttons of the workout page) are 56pt and pinned at the bottom in reach of the thumb, over the content that scrolls behind them. A main button, the send button or a weekday that isn't ready or isn't picked is an outline with muted words, never a faded fill. A switch that is on has its own green (switch-on), at least 3:1 against its white knob and the card in both modes. A text button (`TapTargetButtonStyle`) is coral words with a 44pt target, in body or, beside a footnote, in footnote.
- **Badge:** "Moved", an ink outline.
- **A workout's name:** one mapping (`Activity`) for the calendar entry, the week picture, the rows and the notifications: Run, Long run (a run of an hour or more), Walk, Strength, Yoga, Ride, Swim, Stretch, Elliptical; an activity outside the list goes by its own name, else "Workout"; a rest day is never written to the calendar.
- **Forgetting by asking:** a sentence that names a day ("forget yesterday", "wipe 2026-11-21", "the 21st") gets the card for that day alone, "Forget Saturday, November 21?", with what is deleted said in full; everything is offered only when the sentence names no day and nothing narrower; a sentence that can't be placed gets "Forget one day, or everything?" with Keep (filled), "One day" (opens What I remember) and "Everything" (asks once more). Nothing is deleted from a sentence.
- **Today without a key and with nothing planned:** under the Connect scene, "With a key" over three ruled lines on what a key gives, then one muted line on where the key goes. No second button.
- **Launch:** the launch screen and the first frame are the surface colour, then the skeleton; nothing flashes white.
- **Destructive questions:** the safe choice is the filled or default one ("Keep"); the destructive one is quiet text in the warning colour, or the system's destructive role.
- **First setup, once:** left halfway, it opens again on the same page; done, it never shows again.
- **Google Calendar:** a row like the others wherever sources are named, with "Connect" until it is connected. First setup: "If you plan in Google. Read only: when and where, never titles.", with "Not now" under "Connect", then "Connected". Settings, What I use: the account's address, one line on what is read, and "Disconnect". On Today, "Connect" and "Not now" beside one line when the iPhone's calendar is empty, and "I can’t see new events in your Google Calendar" with "Connect again" when Google ended the sign-in. Why a try failed is one line under the button.
- **Loading:** a screen that works something out shows the buddy walking over one muted line ("Working out the week…"), never the system's spinner (`LoadingView`).
- **What didn’t go through:** one footnote in the warning colour right under the scene or at the top of the screen where it was tapped: an "Add" or "Confirm" that didn’t happen, a change that wasn’t saved on the phone, a plan that didn’t reach the calendar. A preview made without seeing any calendar says so before "Confirm".
- **Nothing staged:** everything a person sees comes from their own Apple Health and calendar, the forecast where they are, or their own answers. The first time each thing really happens (a moved workout, a rain check, a shoe check), one muted line says so, once.
- **Shoe question and heads-up:** one question, asked once to someone who runs, in What I remember once a run is seen and on Today once a run is on the plan: "When did you start using your current running shoes?" with a date, an optional name, Save (the one button) and "Not now" as quiet text. From 480 km, one muted footnote under a 1pt rule says how far the pair has gone, with "I have new shoes". At 640 km the worn-shoes card takes over.

## Do's and Don'ts

- Do keep each colour to its one job, and the display face to what the agent says.
- Do write progress as a sentence ("2 of 3 this week").
- Do keep the last good screen up with a quiet label instead of a spinner; a screen with nothing to keep shows the walking buddy.
- Don't use rings, charts, progress circles or confetti.
- Don't show minus points or red at a missed workout.
- Don't stack cards or nest a card inside a card.
- Don't add shadows, gradients, tinted tiles or colors outside the asset catalog.
- Don't put neon accents or glowing edges on dark surfaces.

## Motion

- **Approach:** minimal-functional between moments; the buddy and the tour carry the authored ones. One thing moves at a time. Transforms and opacity only; every clock stops when its view is off screen or the app is in the background.
- **Easing:** enter(ease-out) exit(ease-out) move(ease-in-out)
- **Duration:** micro 80ms, short 200ms, medium 300ms, long 600ms; one change on a screen (a turned page, a block that fills) takes 250ms, `motion.change-seconds`
- **Authored moments:** the pine buddy from its own body, nothing else. In the tour at most one or two things change at a time in the example, 150–450ms, ease-out to enter and ease-in to leave. Outside the tour the only things that loop are the buddy's own: walking while something is worked out, and breathing at rest; no confetti or particles. Each is still under Reduce Motion.
  - **Today:** wave (1.9s), then rest; a 2.2s cheer when a workout is done or added.
  - **At rest:** the buddy breathes: 4.2s in and out, ease-in-out, 1.2% larger and 1.5pt up with a full breath, from its feet. It stops off screen, in the background and under Reduce Motion.
  - **Hi:** arm up (300ms ease-out), about 2.5 swings at 2 per second, arm down (300ms). Today waves once when it opens, then stands.
  - **Cheer:** three 500ms hops with arms pumping and a squash on each landing, then a small bounce.
- Onboarding's pages slide in (250ms); instant under Reduce Motion.

## Decisions Log

Newest first. **Added** is new, **Changed** replaces what was there, **Fixed** puts right what was wrong. Where two rows disagree, the newest one wins; an older row says what replaced it.

| Date | Kind | Decision | Why |
|------|------|----------|-----|
| 2026-12-21 | Added | Every number has a name | The same dash, faded dot and 250ms were typed out in several files, so one could change without the others. A value used twice for one job is a token now, and a one-off is a named constant that says why it is one. Nothing looks different |
| 2026-12-21 | Changed | One colour for text buttons | They were coral, ink or muted from screen to screen, so what could be tapped had to be guessed. All are coral now, apart from words on a sky or in a top bar (ink) and buttons that delete (warning) |
| 2026-12-21 | Added | The buddy breathes at rest | A still figure looked switched off. One slow breath of 4.2s is the only loop that isn’t telling the person something, so it is small, and off under Reduce Motion |
| 2026-12-21 | Added | A loading view of our own | The system’s spinner said nothing and looked like another app. The buddy walks, and one line says what is being worked out |
| 2026-12-21 | Changed | One line, and the rest a tap away | Settings and My rules explained in paragraphs that nobody reads. What leaves the phone is still there in full, under "What leaves this phone" |
| 2026-12-21 | Fixed | The guide and the code say the same | Every token has one name in both, a script compares them, the display font is the one a clean copy really draws, and spacing and corners off the scale are gone |
| 2026-12-16 | Added | Show the workout, not its name | "Strength at 12:00" said nothing about what to do, so its movements’ pictures are on Today. The week picture draws the person’s own events, as the tour promises. Settings no longer counts AI calls and tokens: they mean nothing to the person, and the app can’t price every service. |
| 2026-12-16 | Changed | The tour says it, then shows one piece | Whole screens scaled into a frame were too small to read, moved on before they were read, and never said what the app does. Each page now says one thing in plain words and plays one enlarged piece of the app, at the person's pace. |
| 2026-12-16 | Changed | Colour from the hour | One pine green on the title, the button, the dashed days, the links and the calendar left nothing standing out, and hid the tree itself. The colour now comes from the sky of the workout on screen; ink says, coral is tapped, and green belongs to the pine buddy and "done". The ground takes each hour's own colour, since a green pine on green hills disappears. |
| 2026-11-24 | Fixed | Controls you can see and reach mid-workout | A secondary button's outline is drawn in the muted text colour, at least 3:1 against the surface, since the rule colour (about 1.2:1) is too faint for a control; button words wrap at large text sizes; the main buttons of a day at home are 56pt and pinned at the bottom in reach of the thumb. Lock-screen notifications never name a calendar event. |
| 2026-11-22 | Fixed | Nothing unchecked is shown | Every week shown passes the plan check: the AI's, the rules' own, and the starter walks, which shrink to what passes. |
| 2026-11-22 | Changed | Safe choice first, no waiting on memory | Launch is the surface colour, the preview block holds only its time, the empty What I remember says what will show up, "Keep" is the default on every destructive question, and the week shows before the day's memory update. |
| 2026-11-21 | Changed | Real triggers only | Rain comes from the forecast, shoe wear from running distance in Apple Health, a moved workout from the real calendar. |
| 2026-11-21 | Changed | Nothing to buy | The app never orders or pays. For worn shoes it opens the pages the search returned and asks afterwards whether there is a new pair. |
| 2026-11-21 | Changed | The tour shows the real app | Illustrated scenes and props on the buddy were unclear. The tour plays the real screens in a frame with a tap ring; the buddy keeps only its wave, walk and celebrate. **Replaced in part or whole:** Replaced 2026-12-16 by "The tour says it, then shows one piece": whole screens were too small to read. |
| 2026-11-21 | Added | "Not now" stops a memory fact | Memory comes only from data. Answers are not written into it: one tap on "Not now" stops the usual time the suggestion rested on, and What I remember lists each fact with "Stop using this" and what was stopped with Restore. |
| 2026-11-21 | Changed | The buddy as guide | The first open should draw people in with motion and things they can see, with less technology on screen: a four-scene tour, What I noticed as a dot strip, the next workout as Today's hero, the week with the buddy on it, plain words everywhere. **Replaced in part or whole:** The four scenes of the tour were replaced the same day by "The tour shows the real app": they were unclear. |
| 2026-11-21 | Changed | Minimal Swiss pass | Flat surfaces with 1pt rules instead of shadows, the 8pt grid, one text hierarchy, tabular numbers, equal 48pt buttons. The pine accent stays the only accent, for the primary action and what the agent did. **Replaced in part or whole:** The single pine accent was replaced 2026-12-16 by "Colour from the hour": nothing stood out. |
| 2026-11-20 | Added | Pine buddy | One original character, a round pine with running shoes. Its own motion is the only authored motion, so the no-confetti rule stands. |
| 2026-11-20 | Added | Tailored-training proposition | The value is picking the right, sustainable workout from health data and calendar time. A coach voice that cites its data; the pine as the one image, including the week's progress. **Replaced in part or whole:** The pine as the week's progress was replaced 2026-11-21 by "The buddy as guide": a sentence says it more plainly. |
| 2026-11-19 | Added | Initial design system | Light green-tinted neutrals, one pine accent and one display face that belong to the agent. **Replaced in part or whole:** Colours replaced 2026-12-16 by "Colour from the hour": one green everywhere hid the buddy. |
