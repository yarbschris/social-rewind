# 0014: Sleep mode locks everything at night

**Status:** superseded by ADR 0018 (focus schedules), 2026-12-06. Plan: [plans/screen-time-controls.md](../plans/screen-time-controls.md).

## Context
Late-night scrolling is the habit many users most want to break. Unlock windows and post mode both open things up, so a nightly lock has to override them.

## Decision
- **The setting:** one sleep schedule for every platform (start, end, weekdays), off by default, 22:30–07:00 when first turned on. It lives on Home under *Sleep mode*.
- **What it locks:**
  - Every picked native app, even one whose lock toggle is off. `LockPolicy` checks sleep first: sleep > temporary unlock > unlock window > locked.
  - Post mode can't start during it, and a session running when it starts is overridden.
- **The filtered browser** shows *Sleep mode* instead of the page. This is enforced in the app, as daily limits are (ADR 0013). Shielding Social Rewind itself would also lock its settings.
- **Screen Time activities:** sleep registers repeating activities (`sleep.daily`, or one per weekday) beside the unlock windows. They count toward the same cap of 16.
- **PIN:** turning it on, lengthening it or adding days is free. Turning it off, shortening it, dropping a day or moving it needs the PIN (`Loosening.sleep`, by minutes of the week).
- **Wording:** the shield says "Sleep mode until 07:00", and its secondary button reads "Close".

## Consequences
- The same device checks as unlock windows apply: overnight repeating schedules and the activity cap.
- As with every lock here, deleting the app or changing the clock gets around it (ADR 0005).
