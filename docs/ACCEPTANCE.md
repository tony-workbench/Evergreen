# Acceptance

**This is what we expect, not a report.** No row has a result for version 0.1.0 (2) yet: the named tests run in the simulator on made-up data, and nothing here has been accepted on a real iPhone. A result belongs to one commit and one build, and is written in that change's pull request.

**One write** means one event created, moved or removed on the Evergreen calendar; count them in the Calendar app, or as the calls the test's calendar recorded. A request to an AI service is counted once for each question, however often it was tried again.

**Engineering fills in** for each new row: which test proves it, which permission and saved data it needs, and what two things at once do.

How to read a row: **Kind** is normal, error (failure or no permission), kept (relaunch, repeats, later taps) or recovery (older data, partial results, going back). **Warns** marks a preference the person may overrule; everything else that says "nothing is written" blocks. "By hand" gives the steps; **iPhone** means only a real one can show it.

## Core promises

These hold in every feature and are tried first.

1. Tapping "Add to plan" several times makes one event.
2. There is one preview at a time, the newest.
3. A move changes the event; it never leaves a copy.
4. Undo puts back the time, the length and the event as they were.
5. Only the suggestions the person chose are added.
6. Nothing is deleted or forgotten without a confirm.

## Ways in, and which ask first

| Change | Ways in | Asks first |
| --- | --- | --- |
| Add a suggestion | "Add to plan", a dashed block, "Add all", a sentence | The tap is the answer. A preview when something else has to move, and for every sentence |
| Move or cancel | The plan's row, a sentence | Row: the time you pick is the answer. Sentence: preview |
| Move off a meeting | The card on Today, a button on its notification (`AppModel+Clashes.swift`) | Always. Without a yes nothing moves; "Keep it" is remembered. The question can be turned off |
| Change or delete an Evergreen event | The Calendar app, or a calendar that syncs with it (`AppModel+CalendarEdits.swift`) | The change there is the answer. The plan follows, with Undo or "Put it back" |
| Move to the day's next time | By itself, on a day at home with no time picked | No. The reminder says so; can be turned off |
| Stop a memory | What I remember, "Not true for me" | No, with Undo or Restore |
| Stop, forget or restore | A sentence, or the memory agent's tool | Always |
| Forget everything | What I remember, a sentence | Always |
| Move or drop a run for rain | The rain card's buttons (`moveForRain`) | The tap is the answer |
| Short breaks on a rainy afternoon | The card on Today (`addRainSnacks`) | The tap is the answer |
| Take back a move or an added workout | Undo on the screen | The tap is the answer |
| Save a finished workout to Apple Health | "Finish" on the workout page (`AppModel+Workout.swift` calls `WorkoutWriter`) | The tap is the answer, and only with Health's write permission |
| Answer a notification | Its buttons (`Notifier.swift`, then `AppModel+Reminders.swift`) | The button is the answer. While the phone is locked it is kept and carried out after unlocking |
| Background refresh | iOS wakes the app (`Background/Refresh.swift`) | No. It plans, sends reminders, asks about a meeting on a workout and takes over what was changed on the Evergreen calendar; it adds nothing |
| Connect Google | "Connect" in the three places below (`GoogleConnectButton.swift`) | The tap, then Google's own page |
| Disconnect Google, or remove the AI key | Settings | The tap is the answer |
| Try a request again | By itself (`AITransport.swift`, `ReadTries.swift`) | Not needed: reading only. The Google sign-in code is sent once |

"Connect Google" is one button in three places: first setup (`PermissionsView`), Settings, and Today when the calendar is empty (`CalendarEmptyNotice`). `GoogleCalendarTests.everyConnectButtonIsTheSameOne` holds them to that, and `connectingBringsTheEventsIntoThePlanningAndDisconnectingTakesThemOut` covers what it does.

## What only warns, and what blocks

| | What | Then |
| --- | --- | --- |
| Warns | A time the person names outside their own hours, or near a meal | It is kept as said and shown in the preview |
| Warns | A shorter session than usual, or another order of the week's days | It is shown before it is added; nothing is refused |
| Blocks | No access to the calendar | Nothing is written; the plan stays in the app |
| Blocks | A time that has passed, or one outside the week (runs before a race go further ahead, up to its date) | Nothing is written; a line says why |
| Blocks | A time on top of an event or another workout | Another time is offered |
| Blocks | A workout that is no longer on the plan | Nothing is written, and it doesn't come back |

Rows below say **warns** where the first kind is meant.

## 1. Plan a week

| # | Kind | Do this | Passes when | Proof |
| --- | --- | --- | --- | --- |
| 1.1 | Normal | Open Today with a key and four weeks of runs | A week is shown and each suggestion names what it rests on; nothing is written | `PlanAgentTests.aValidWeekIsShownWithWhatItRestsOn` |
| 1.2 | Normal | Tap "Add to plan" twice, then Undo | One event appears and Undo removes it; no second event at any time | `CalendarWritesTests.addToPlanCreatesOneEntryASecondTapCreatesNoneAndUndoDeletesIt` |
| 1.3 | Normal | Add a suggestion that needs another workout to move | A preview shows both changes; nothing is written before Confirm | `OrchestratorTests.anAcceptedSessionIsPlacedAsAPreviewAndOnlyConfirmingWritesIt` |
| 1.4 | Normal | Add all of a group | Only that group's sessions are added; suggestions outside it stay open | `ViewLogicTests.aGroupsButtonsCountItsSessionsAndAddAllNeedsMoreThanOne` |
| 1.5 | Normal | "Not now" on a suggestion | It goes, its line says so with Undo, and the habit isn't planned again | `DeclineAndRestoreTests.notNowLeavesItsLineWithUndoWhateverTheNextWeekHolds` |
| 1.6 | Error | The model plans over the weekly limit | The reasons go back and only the corrected week is shown; the first one is never seen | `PlanAgentTests.aWeekOverTheLoadCapGoesBackAndTheRevisedOneIsShown` |
| 1.7 | Error | Three wrong answers in a row | The rules' week is shown; no error page | `PlanAgentTests.afterThreeFailedRoundsTheRulesWeekIsUsed` |
| 1.8 | Error | A reason rests on a stopped or unknown memory | The week is refused; that reason is never shown | `PlanAgentTests.aWeekRestingOnAStoppedOrUnknownKeyIsRejected` |
| 1.9 | Error | No key | Today offers to connect one and no request is sent; plan and calendar still work | `NoKeyTests.withNoKeyNoModelIsAskedAndTodayAndAskSayToConnect` |
| 1.10 | Error | The key is refused | Today says to check the key; the rules' week isn't kept as the AI's | `WeekCacheTests.aWeekFromTheRulesIsNotKeptAndARefusedKeyIsSaid` |
| 1.11 | Error | Add a suggestion whose time has passed | A line says the time is over; nothing is written for it | `PlacementOutcomeTests.aSuggestionWhoseTimeIsOverIsNotAdded` |
| 1.12 | Kept | Open the app again the same day | The same week shows without a new request | `WeekCacheTests.theSameDayMemoryAndCalendarDoNotAskTheAIAgain` |
| 1.13 | Kept | The calendar changes while a week is planned | The week shown is for the new calendar; the older answer isn't shown over it | `WeekCacheTests.aCalendarThatChangesWhileAWeekIsPlannedPlansItAgain` |
| 1.14 | Kept | Two parts of the app ask for a week at once | One request is made and both get its result | `WeekCacheTests.twoCallersShareOnePlanning` |
| 1.15 | Recovery | Bring back a habit stopped by "Not now" | The suggestion can come again; nothing is added by itself | `DeclineAndRestoreTests.restoreInWhatIRememberBringsTheSuggestionBack` |
| 1.16 | Recovery | Open a store from an older build | The plan is there as it was; no item is lost or doubled | `RealDataTests.aStoreFromAnOlderBuildOpensAsThePersonsOwn` |

**Over the whole feature.** Refused if anything reaches the calendar without a yes, or a reason is untrue. Tried separately with Gemini and with one service of the other kind. Pending on a real iPhone: a week from the person's own history. For the product owner: whether the reasons read like a person.

## 2. Ask

| # | Kind | Do this | Passes when | Proof |
| --- | --- | --- | --- | --- |
| 2.1 | Normal | "Move Sunday's run to the afternoon", Confirm | The one event moves; nothing changes before Confirm | `CalendarWritesTests.aConfirmedMoveUpdatesTheEntryAndNothingChangesBeforeConfirm` |
| 2.2 | Normal | Cancel a workout in a sentence, Confirm | Its event is gone; other workouts keep their times | `CalendarWritesTests.aConfirmedCancelDeletesTheEntry` |
| 2.3 | Normal | "Make it 45 minutes", Confirm | The end changes; the start stays | `CalendarWritesTests.aConfirmedResizeChangesTheEntrysEndAndLeavesItsStart` |
| 2.4 | Normal | "A walk this weekend" | The time is on Saturday or Sunday; no other day | `CalendarFlowTests.aWeekendIsTwoDaysAndATimeSaidIsThatTime` |
| 2.5 | Normal | Move or skip a suggestion that isn't added yet | The preview names that suggestion; it isn't added behind the person's back | `CalendarFlowTests.aSuggestionCanBeMovedOrSkippedInASentenceBeforeItIsAdded` |
| 2.6 | Normal | Ask for a workout without a time (**warns**: a time you name outside your hours is kept) | The time chosen is inside the hours in My rules | `CalendarFlowTests.aTimeTheAppPicksStaysInTheHoursOfTheRules` |
| 2.7 | Error | "Don't cancel my run" | An answer says nothing changed; no preview appears | `AskFlowTests.notToCancelIsAnsweredAndNothingIsPreviewed` |
| 2.8 | Error | "Not Tuesday", and the model picks Tuesday | The answer goes back; Tuesday is never previewed | `RuledOutTests.aModelThatPicksTheRuledOutDayIsSentBack` |
| 2.9 | Error | More than 2,000 characters | A line says it is too long and the sentence stays in the field; nothing is sent or cut | `AskFlowTests.aSentenceThatIsTooLongIsKeptAndNotSent` |
| 2.10 | Error | A day outside the week, or two requests at once | It is said in words; no guess is written | `CalendarFlowTests.aDayOutsideTheWeekOrAPastRaceGoesBackAndTwoRequestsAreFlagged` |
| 2.11 | Error | Offline, "cancel tomorrow's workout" | Simple word matching makes a preview; nothing is written without Confirm | `CalendarFlowTests.cancelAndMoveSentencesThatNameAPlannedWorkoutAreReadByCode` |
| 2.12 | Error | Cancel while it is thinking | The question ends and no card appears later | `AskFlowTests.aCancelledQuestionNeverPutsACardUp` |
| 2.13 | Kept | Ask again before the first answer | Only the second answer shows | `AskFlowTests.aSecondQuestionReplacesTheFirst` |
| 2.14 | Kept | A meeting appears after the preview, then Confirm | A new preview is shown; the old time isn't written | `PlacementOutcomeTests.aMeetingMadeSinceThePreviewStopsItAndShowsANewOne` |
| 2.15 | Kept | The workout was removed after the preview, then Confirm | A line says so; the workout doesn't come back | `PlacementOutcomeTests.aWorkoutTakenOffSinceThePreviewIsNotPutBack` |
| 2.16 | Kept | Leave a preview open past its time, then Confirm | A line says the time is over; nothing is written | `PlacementOutcomeTests.aTimeThatIsOverIsNotWritten` |
| 2.17 | Recovery | The service is changed while it answers | The answer already on its way may still show; the new connection stays as set | `AskFlowTests.anAnswerArrivingAfterTheServiceWasSwitchedChangesNoConnection` |
| 2.18 | Error | The AI service says the account's limit is used up | A busy limit (429) is tried three times in all, an unpaid one (402) once; then a line says so and nothing changes | `RetryTests.aPassingFailureIsTriedAgain`, `GeminiClientTests.aRefusalBecomesAPlainFailureWithoutTheKey` |
| 2.19 | Recovery | A busy service answers at the second try | One answer shows and one change is previewed | `RetryTests.threeTriesAtMostAndTheFirstFailureIsTheOneReported` |

**Over the whole feature.** Refused if a sentence changes the calendar without a confirm, or a medical question gets a remedy. Tried separately for each service offered as tested. The measured part is the reading of a sentence, with the prompts named in [PROMPTS.md](../PROMPTS.md). Pending: every other service with a real key.

## 3. Memory and forgetting

| # | Kind | Do this | Passes when | Proof |
| --- | --- | --- | --- | --- |
| 3.1 | Normal | Open the app on a new day | Yesterday is remembered once; a relaunch doesn't do it again | `MemoryEngineTests.aRelaunchDoesNotRollYesterdayAgain` |
| 3.2 | Normal | Stop a line | It isn't sent to the AI or planned on; the other lines stay | `MemoryEngineTests.aStoppedFactIsNotSentAndComesBackWhenRestored` |
| 3.3 | Normal | Forget a day | The facts of that day are gone; no other day is | `MemoryEngineTests.forgettingADayAKindOfFactOrEverythingAndRestoring` |
| 3.4 | Normal | "Forget everything", confirm | Everything kept about the person is gone; rules, key and coming workouts stay | `ForgetEverythingTests.everyKeptTraceGoesAndTheSettingsStay` |
| 3.5 | Normal | "What do you remember about me?" | The answer holds only lines from the list | By hand: `-uiTest runner -uiAsk "What do you remember about me?"`, compare with `-uiScreen memory` |
| 3.6 | Error | The model asks to stop or restore a line | A card asks the person; nothing changes before the yes | `MemoryAgentTests.theAgentsToolsOnlyAskAndThePersonsConfirmDoesIt` |
| 3.7 | Error | "Forget Tuesday" and other narrow requests | Only the narrow thing is offered, or a question; never everything | `MemoryAgentTests.theMatcherNeverGuessesTheLargerDeletion` |
| 3.8 | Error | A confirmed change that didn't work | It says it didn't work; "Done" isn't shown | `MemoryAgentTests.aConfirmedChangeThatDidntHappenIsSaidAndNotLogged` |
| 3.9 | Error | Memory can't be read | It says it couldn't be read; it doesn't say there is nothing | `MemoryAgentTests.whatCouldNotBeReadIsNotSaidToBeEmpty` |
| 3.10 | Error | The model proposes something the facts don't hold | It goes back or is dropped; the list never shows it | `OrchestratorTests.whatTheEngineWouldRefuseGoesBackBeforeAnythingIsWritten` |
| 3.11 | Kept | Forget everything while the daily update runs | The late answer writes nothing | `OrchestratorTests.aLateMemoryAnswerWritesNothingAfterForgetting` |
| 3.12 | Kept | Forget everything while the week is filled in | The week that was being made doesn't come back | `ForgetEverythingTests.aWeekStillBeingFilledInDoesNotComeBack` |
| 3.13 | Kept | Forget, then meet the same rain and shoes again | They are said as for the first time | `ForgetEverythingTests.theChecksForgetWhatTheySaidAndSaw` |
| 3.14 | Recovery | The service is down for the daily update | Yesterday's list stands and the rules plan; the list isn't emptied | `OrchestratorTests.whenTheModelIsDownMemoryKeepsYesterdaysTableAndTheRulesPlan` |
| 3.15 | Recovery | Delete and install the app again | No key or sign-in is left from before; an app already in use keeps its own | `KeptDataTests.aNewInstallClearsTheKeychainOnceAndOnlyWhenItCanTell` |
| 3.16 | Recovery | Look at the memory files in a backup | They aren't in it | `KeptDataTests.aKeptFileIsLeftOutOfTheBackup`; iPhone: restore a backup to a second phone |

**Over the whole feature.** Refused if anything forgotten is planned on or said again from what was kept, or a number isn't in the data. Reading Apple Health again after "Forget everything" is expected while reading is allowed, and the screen says so. Pending on a real iPhone: files locked with the phone. For the product owner: is every line something a person would say?

## 4. A workout day

| # | Kind | Do this | Passes when | Proof |
| --- | --- | --- | --- | --- |
| 4.1 | Normal | Start, do every set, Finish | The day is marked done and one workout is saved to Health; Start is gone | `KeyPathUITests.testStartDoEverySetAndFinish` |
| 4.2 | Normal | "Too hard" on a movement | A line says what changed and the easier one comes; the harder one isn't offered again by itself | `KeyPathUITests.testTooHardSaysWhatItDid` |
| 4.3 | Normal | Skip today, then take it back | The day is skipped and comes back with its session; the reminders follow | `KeyPathUITests.testSkipTodayAndTakeItBack` |
| 4.4 | Normal | Pick one time in the week table | Only that time reminds; the session doesn't move by itself | `HomeDayFlowTests.nothingMovesByItselfWithATimePickedOrTheSessionOpened` |
| 4.5 | Normal | The first session with no equipment | Every movement can be done with what the person has; it stays inside the length set | `WorkoutContentTests.aFirstSessionFitsTheRulesAndUsesOnlyWhatThePersonHas` |
| 4.6 | Error | The AI picks wrong movements three times | The rules' session stands; no movement outside the library shows | `ContentAgentTests.afterThreeWrongAnswersTheRulesContentStands` |
| 4.7 | Error | Health refuses to save | The session still counts towards the week; it isn't lost | `HomeDayFlowTests.aSessionAppleHealthCouldntTakeStillCounts` |
| 4.8 | Error | Type crossed hours in My rules (**blocks** saving) | The problem is said right there; the wrong hours aren't used | `KeyPathUITests.testMyRulesSaysWhatIsWrongAtOnce` |
| 4.9 | Error | Go offline in the middle | The page says so and every set still counts; coming back makes no double | `HomeDayFlowTests.goingOfflineMidSessionLosesNothingAndComingBackDoesntDuplicateIt` |
| 4.10 | Error | Seven notifications due on a day | Six are sent, none at night | `WorkoutRemindersTests.everyNotificationSharesTheDaysSixAndNoneComeAtNight` |
| 4.11 | Kept | Close the app halfway, open it the same day, then the next | The sets are there the same day; the next day starts fresh | `WorkoutContentTests.halfDoneWorkIsKeptForTheSameDayOnly` |
| 4.12 | Kept | "Already done" on a reminder, then Finish | The day counts once and Health gets one workout | `WorkoutRemindersTests.finishingAfterAlreadyTrainedCountsOnceAndWritesHealthOnce` |
| 4.13 | Kept | Tap an old reminder for another day | The week opens on that day; today's workout doesn't start | `FlowUITests.testAnotherDaysReminderOpensTheWeekOnThatDay` |
| 4.14 | Kept | Answer on the lock screen while the app isn't running | The answer counts after the unlock | `KeptStoreTests.anAnswerOnTheLockScreenIsKeptWhenTheAppStartedLocked`; iPhone |
| 4.15 | Recovery | Update from a build that kept the log in the settings | The log is in the store once; nothing is doubled | `KeptStoreTests.theLogInTheSettingsMovesToTheStoreOnce` |
| 4.16 | Recovery | Part of the log can't be read | The rest of it still counts; only that row is lost | `KeptStoreTests.oneUnreadableRowLosesOnlyItself` |
| 4.17 | Kept | Finish before the suggested hour, with the session not on the plan | Today suggests the next day's session; no place offers today's again, until "I haven't trained yet" | `DoneTodayTests.noPlaceOffersTodaysStrengthOnceItIsDone`, `takingItBackBringsTheSuggestionBackAlsoAfterANewWeek` |

**Over the whole feature.** Refused if a session holds a movement marked "can't do" or left out, or runs past the length. Hours, length and rest days are the person's own and can be changed; equipment and "can't do" always block. Pending on a real iPhone: saving to Health, the lock-screen buttons, the countdown with the screen off. For the product owner: is the first session right for someone who hasn't trained for a year?

## 5. Changes by itself

| # | Kind | Do this | Passes when | Proof |
| --- | --- | --- | --- | --- |
| 5.1 | Normal | Put a meeting on an added workout | Today and one notification ask, with the nearest free time; the workout and its event stay where they are | `MeetingMoveTests.aMeetingOnAWorkoutIsAskedAboutOnceAndMovesNothing` |
| 5.2 | Normal | Say "Move", then Undo | The one event goes to the new time and back; it isn't asked about again for that meeting | `MeetingMoveTests.aYesMovesItAndUndoPutsItBackForGood` |
| 5.3 | Normal | Rain due on tomorrow's run | A card asks to move or go indoors; the run doesn't move by itself | `TriggerCenterTests.rainOnASessionIsNotifiedOnceHoweverOftenItIsChecked` |
| 5.4 | Normal | A home session's time passes without a start | Plan and calendar go to the day's next time; there is still one event | `HomeDayFlowTests.aTimePassedWithoutAStartMovesThePlanAndTheCalendarToTheNextTime` |
| 5.5 | Normal | Shoes reach 480 and 640 km | Each is said once | `TriggerCenterTests.eachShoeThresholdIsNotifiedOnce` |
| 5.6 | Error | No free time near the meeting | The question has no "Move": keep it, or pick another time | `SlotDefenseTests.whenNothingNearbyIsFreeItOffersNoTime` |
| 5.7 | Error | The switch for meetings is off, also from an older build | Nothing is asked and nothing moves | `MeetingMoveTests.withAskingOffNothingIsAskedAndNothingMoves` |
| 5.8 | Error | Location was refused | No rain card, and the question isn't asked again | `TriggerCenterTests.aDenialTurnsRainOffAndIsNeverAskedAgain` |
| 5.9 | Error | Rain check is off | No forecast and no place is looked up | `RainSwitchTests.withTheRainCheckOffNoForecastAndNoPlaceSearchAreMade` |
| 5.10 | Error | The workout is under way when a meeting lands | It isn't asked about | `SlotDefenseTests.aWorkoutAlreadyUnderwayIsNotAskedAbout` |
| 5.11 | Kept | Close and open the app after a notice | The same thing isn't said twice | `TriggerCenterTests.aRelaunchDoesNotNotifyAgain` |
| 5.12 | Kept | Put a rain card away | It stays away, also when a check was running | `TriggerCenterTests.notNowPutsARainAskAway` |
| 5.13 | Kept | A notice that couldn't be sent at night | It is said at the next check, once | `TriggerCenterTests.aClashThatCouldNotBeSentIsAskedAboutAtTheNextLook` |
| 5.14 | Recovery | The phone is locked during a background check | Nothing is written and nothing kept is emptied; the check runs again later | `HealthReadTests.aLockedPhoneSkipsTheReadAndWritesNothing`; iPhone |
| 5.15 | Recovery | Health can't be read this time | The history stays as it was | `HealthReadTests.aReadThatFailsKeepsTheHistoryThereWas` |
| 5.16 | Kept | "Keep it", then open the app again and again | It isn't asked again until the meeting or the workout has another time | `MeetingMoveTests.keepItSticksUntilTheMeetingOrTheWorkoutChanges` |
| 5.17 | Kept | Say "Move" after the free time was taken, or the meeting is gone | Nothing moves; a line says why, with a new question if there is still a clash | `MeetingMoveTests.aYesToATimeTakenSinceMovesNothing`, `aYesWhenTheMeetingIsGoneMovesNothing` |
| 5.18 | Normal | Answer with a button on the notification | "Keep it" and "Move" do the same as on Today | `MeetingMoveTests.theNotificationsButtonsAnswerIt`; iPhone |
| 5.19 | Kept | Put a workout on a meeting yourself | It stays and isn't asked about; a meeting made there later is | `MeetingMoveTests.aTimeThePersonPickedOnAMeetingIsNotAskedAbout` |

**Over the whole feature.** Refused if a workout moves off a meeting without a yes, something moves twice or with its switch off, or a meeting's title shows on the lock screen. Undo puts back the time; it can't take back a notification already seen. Pending on a real iPhone: how late iOS runs the background check. Decided by the owner on 2026-12-21: ask before moving.

## 6. Calendars

| # | Kind | Do this | Passes when | Proof |
| --- | --- | --- | --- | --- |
| 6.1 | Normal | Allow the calendar and add a workout | One event appears on the Evergreen calendar; no other calendar changes | `CalendarWritesTests.addToPlanCreatesOneEntryASecondTapCreatesNoneAndUndoDeletesIt`; iPhone |
| 6.2 | Normal | Connect Google and tick calendars | Workouts keep clear of those events; their titles are never asked for | `GoogleCalendarTests.connectingReadsTheTickedCalendarsWithoutTitles` |
| 6.3 | Normal | The same event on both calendars | It counts once | `GoogleCalendarTests.anEventOnBothCalendarsCountsOnce` |
| 6.4 | Normal | Disconnect Google | Its events no longer count, here and at Google the sign-in is ended | `GoogleCalendarTests.disconnectingForgetsItHereAndAtGoogle` |
| 6.5 | Error | Refuse the calendar | The plan works in the app and a notice says it isn't on the calendar; nothing is written | `CalendarWritesTests.withCalendarAccessOffThePlanStaysInTheAppAndNothingIsWritten` |
| 6.6 | Error | The calendar refuses a write | A line says so until it works; it doesn't say it is on the calendar | `PlacementOutcomeTests.aCalendarThatCannotBeWrittenIsSaidUntilItCan` |
| 6.7 | Error | Close Google's page, or say no there | Nothing is connected and the page can be opened again | `GoogleCalendarTests.aNoOrAClosedPageConnectsNothing` |
| 6.8 | Error | A Google calendar with more than can be read | From there on the time counts as unknown, not as free | `PlacementOutcomeTests.timeGoogleWasTooFullToReadIsNotPlannedAsFree` |
| 6.9 | Error | Offline, or the sign-in ended | The last reading stands and Settings says so; it isn't shown as empty | `GoogleCalendarTests.withoutNetworkTheLastReadingStandsAndAnEndedSignInIsSaid` |
| 6.10 | Kept | Tap Connect twice | One sign-in opens | `GoogleCalendarTests.twoConnectsAtOnceMakeOneSignIn` |
| 6.11 | Kept | Move a workout, then sync again | The same event has the new time; there is no second | `CalendarSyncTests.aMovedItemUpdatesItsEvent` |
| 6.12 | Kept | Sync when nothing changed | No event is touched | `CalendarSyncTests.matchingEventsAreLeftAlone` |
| 6.13 | Kept | Type a note on an Evergreen event in the Calendar app, then sync | The note stays | `CalendarSyncTests.wordsThePersonTypedOnAnEventStay` |
| 6.14 | Recovery | Two events for one workout, from an older build | One stays | `CalendarSyncTests.aDuplicateEventIsDeleted` |
| 6.15 | Recovery | Events written by an older build | They are taken over; none is made again beside them | `CalendarSyncTests.anEventWithTheDayInItsKeyIsTakenOver` |
| 6.16 | Recovery | A Google sign-in with the older, wider permission | It keeps working without a new sign-in | `GoogleCalendarTests.theSmallerPermissionIsEnoughAndSoIsTheOldOne` |
| 6.17 | Normal | Drag or stretch an Evergreen event in the Calendar app | The plan has the new time and length; the old ones are never written back; Undo works. A run stretched to an hour is renamed "Long run" | `CalendarTakeOverTests.aNewTimeAndLengthAreTakenOverAndNeverWrittenBack`, `aRunStretchedToAnHourIsRenamedAndKeepsThePersonsTimes`, `CalendarEditTests.noWriteEverCarriesAnotherTimeOverThePersons`; iPhone |
| 6.18 | Normal | Delete an Evergreen event there | Within a couple of minutes the workout is off the plan and Today offers "Put it back" | `CalendarTakeOverTests.aDeletedEventTakesTheWorkoutOffThePlanAndPutItBackBringsItBack`; iPhone |
| 6.19 | Kept | Move the workout in the app and, before it is written, in the Calendar app | The calendar's time stands; the app's move stays in the list of what was done | `CalendarTakeOverTests.aChangeThereStandsOverOneWaitingHere` |
| 6.20 | Normal | Drag an event onto a meeting | It stays there and isn't asked about | `CalendarTakeOverTests.movedOntoAMeetingItStaysThereAndIsNotAskedAbout` |
| 6.21 | Normal | Drag an event to another day, or into the past | The plan follows; there is still one event | `CalendarTakeOverTests.movedToAnotherDayThePlanFollows`, `movedIntoThePastItIsNoLongerAhead` |
| 6.22 | Kept | Evergreen moves its own event, or is closed halfway through a write | Its own time isn't taken for yours | `CalendarTakeOverTests.theAppsOwnMoveIsNotTakenForThePersons`, `CalendarEditTests.aWriteCutShortIsStillTheAppsOwn` |
| 6.23 | Error | The calendar can't be read, or only some of its events come back | Nothing is moved, deleted or made twice | `CalendarTakeOverTests.aFailedReadingChangesNothing`, `aPartialReadingIsNoDeletion` |
| 6.24 | Recovery | The Evergreen calendar itself was deleted | A new one is filled from the plan | `CalendarTakeOverTests.aNewCalendarIsFilledFromThePlan`; iPhone |
| 6.25 | Error | Make an event an all-day one | It is left alone and the plan keeps its time | `CalendarEditTests.anAllDayEventIsLeftAloneAndIsNoTime` |

**Over the whole feature.** Refused if an event Evergreen didn't make is changed, or time that couldn't be read is called free. Tried separately on an iCloud calendar, a work account on the iPhone, and Google connected in the app. Pending on a real iPhone: all of these with real accounts. Decided by the owner on 2026-12-21: a time changed in the Calendar app counts.
