# 0011: Native apps are locked by default, with unlock times

**Status:** accepted (2026-12-01). Plan: [plans/screen-time-controls.md](../plans/screen-time-controls.md).

## Context
A locked app used to stay locked all day. Some people want the real app at set times, for example at lunch or on weekends, while keeping the filtered view the rest of the time. Later, a family administrator should be able to set these times.

## Decision
- A locked platform's app is shielded **except during its unlock times**: up to 3 per platform, each with a start, an end and weekdays. An end at or before the start runs into the next day.
- `WeeklyWindow` (RewindCore) holds the times and decides whether a moment falls inside one. `LockPolicy` (ADR 0010) adds the `unlockWindow` reason. Overlapping or back-to-back windows count as one.
- **Screen Time activities:**
  - Each window registers repeating activities: one daily activity when it runs every day, otherwise one per weekday (`ActivityPlan`).
  - Their starts and ends only wake the extension, which re-evaluates the policy.
  - Any change re-registers the whole set.
  - On launch, the set is re-registered only if the monitored names don't match.
- **Limits:**
  - Screen Time intervals must be at least 15 minutes, so windows must be too.
  - Screen Time reportedly monitors about 20 activities at most. Repeating activities are capped at 16, leaving room for the one-off ones (sign-in and post mode), and the editor refuses a change that would go over.
- **PIN:**
  - A change loosens when the new set leaves the app unlocked at any minute of the week the old set didn't (`Loosening.unlockWindows`). That covers adding a window, lengthening one, adding a day, or moving one.
  - Removing or shortening a window never asks for the PIN.
- **Wording:** the shield and Home say when the app opens next ("opens 12:00") or how long it stays open.

## Consequences
- **Needs checking on a device:**
  - repeating schedules with a weekday;
  - windows that cross midnight;
  - the real activity limit;
  - that the shield's text updates once the time passes.
- With every app's windows on different days, the cap of 16 can bite. The editor then suggests using every day or fewer days.
