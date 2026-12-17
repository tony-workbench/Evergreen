// The memory agent's pure engine: no file access, no clock, no model. Every function takes the state object (one JSON file
// per person, see store.mjs) and changes it in place; the caller saves it afterwards.
export { freshState } from './state.mjs';
export { recordFacts, recordOutcomes, recordExtras, dayEvidence, dailyEvidence, supportDays, neighborsFor } from './day-evidence.mjs';
export { applyDaily, checkDaily, confidenceOf, retireSlot } from './apply.mjs';
export { reviewQueue, confirmMemory, rejectMemory, restoreMemory, stopSlots, restoreSlots } from './person.mjs';
export { forgetDay, forgetDayRecomputed, forgetSlots, wipe } from './forget.mjs';
