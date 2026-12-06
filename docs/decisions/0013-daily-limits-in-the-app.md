# 0013: Daily time limits are enforced in the app, not by Screen Time

**Status:** accepted (2026-12-01). Plan: [plans/screen-time-controls.md](../plans/screen-time-controls.md).

## Context
The roadmap first planned daily limits through Screen Time (`DeviceActivityEvent` thresholds). Screen Time measures apps by token. To count Social Rewind at all, the user would have to pick it in the app picker. Even then it would count all of Social Rewind's time, not Instagram's time in our browser. Shielding Social Rewind would also lock its own settings and PIN screen.

## Decision
- **The limit:** each platform gets an optional daily limit on its **filtered browser** (15 minutes to 3 hours, off by default). It's set in the platform's settings.
- **Counting:**
  - The app counts foreground time from timestamps. A visit starts when the browser appears or the app returns to the foreground, and ends when either goes away.
  - Every 15 seconds the time so far is saved to `BrowserUsage` (App Group, per day, split at midnight, kept 7 days) and the limit is checked.
  - Short visits count fully, so reopening can't dodge the limit.
- **Enforcing:**
  - A minute before the limit, a "1 minute left today" notice appears.
  - At the limit, the page is replaced by "Daily limit reached" until midnight, and its media is paused.
  - Opening the browser past the limit shows that screen without loading the page.
- **PIN:** raising or removing a limit needs it; adding or lowering one doesn't.
- **Post mode doesn't count** toward the limit.
- **Previews:** this works in the TestFlight preview too, since it doesn't need Screen Time.

## Consequences
- **Friction, not security** (ADR 0005). Deleting the app or moving the clock gets around it.
- The stats screen now shows minutes per platform today.
