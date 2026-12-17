# 0002. No server; each person brings their own AI key

Written down 2026-12-21. In force.

## Situation

The app needs a language model, and it works from health and calendar data. Someone has to pay for the model and someone has to be trusted with the data.

## Options

1. **A server of ours** that holds one key and passes requests on. The easiest start for people, but we would hold accounts, health facts and a bill.
2. **A model on the phone only.** Nothing leaves. Not every iPhone with iOS 18 has one, and the week plan needs a stronger one.
3. **The person's own key,** sent from the phone straight to the service they pick.

## Decision

Option 3, with any service that speaks one of two common APIs. The key is in the Keychain and goes only to the service it was given for. What is sent is a small table of computed facts, never raw readings, event titles or places.

## What follows

- No account, no analytics, nothing for us to leak, no running cost.
- The first setup asks for a key, which is the hardest step of the app. Everything else works without one.
- Services differ. Only four models have been measured, all through FAL; the others are built to the same API and still to be tried with a real key.
- We can't change a prompt or fix a rule without a new build, and we see no failure unless someone tells us.
- The chosen service's own terms decide what it keeps ([Privacy](../PRIVACY.md#outside-services)).

## Look again when

People can't get past the key, or a model on the phone passes the same evals.
