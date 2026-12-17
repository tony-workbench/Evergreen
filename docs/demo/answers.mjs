// What claude-sonnet-5-6 answered to the example sentences with the app's prompts, about the page's made-up person.
// Written by scripts/demo/record-answers.mjs.
export const answers = [
  {
    sentence: 'Find me 45 minutes to run tonight',
    agent: 'calendar',
    intent: { kind: 'add', activity: 'run', minutes: 45, day: '2026-11-18', partOfDay: 'evening' },
  },
  {
    sentence: 'Move Friday’s run to the afternoon',
    agent: 'calendar',
    intent: { kind: 'move', activity: 'run', targetWorkoutId: 'ses-2026-11-20-run-0700', partOfDay: 'afternoon' },
  },
  {
    sentence: 'What do you remember about me?',
    agent: 'memory',
    text: "You usually run every day of the week around 7 AM, and you do about 7 workouts a week, with 28 runs over the last 28 days. You train at home, without gym equipment. This week your resting heart rate is 55 bpm and you've slept about 7.3 hours a night.",
  },
  {
    sentence: 'Why Friday at 7 AM?',
    agent: 'plan',
    text: "I suggested Friday at 7 AM because you usually run on Fridays around then. The 40 minutes is your usual length too, and it's already on your plan.",
  },
];
