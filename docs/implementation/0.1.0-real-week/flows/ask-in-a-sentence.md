# Ask in a sentence

1. A sentence of up to 2,000 characters is sent.
2. Code looks for forgetting and stopping first; those only put up a card.
3. The router names the agent: calendar, plan or memory.
4. Calendar: one change is read, checked against the week and the days ruled out, and previewed. Plan and memory: an answer in words, from the app's own data.
5. Confirm writes; anything else leaves things as they are.

| If | Then |
| --- | --- |
| No key | Today offers to connect one |
| The key is refused | It says so; no second try |
| Busy, slow or offline | Three tries inside 12 seconds, then word matching in code |
| The answer can't be right | One repair, then the reader in code |
| "Don't cancel ..." | Nothing changes, and it says so |
| A second question or Cancel | The first answer is dropped when it comes |

Tests: `AskFlowTests`, `CalendarFlowTests`, `RuledOutTests`, `RetryTests`.
