# Plan: focus schedules (replacing sleep mode)

**Status:** built (2026-12-06), ADR 0018. The maintainer approved the design on a canvas. Waiting on the device checks in `docs/spikes/instagram-checklist.md`. Decisions from the maintainer are marked "decided".

## What exists today
- **Sleep mode** (ADR 0014) is one weekly window (start, end, weekdays) in `SleepSettings`.
- While it runs, every picked app is shielded, even at its unlock times. Post mode can't start, and a running session ends. Social Rewind's filtered browser closes (`BrowserAccess.sleep`).
- `LockPolicy` precedence: sleep > temporary unlock (post mode, sign-in) > unlock window > locked.
- Turning it off, shortening it, dropping a day or moving it needs the settings PIN (`SettingsLock.sleep`: any minute of the week it no longer covers). Turning it on or lengthening it is free.
- `ActivityPlan` gives it repeating `DeviceActivity` activities: one daily activity if it runs every day, otherwise one per weekday. All repeating activities share a budget of 16.

## What we're building
1. **Any number of focus schedules**, each with a name, weekdays, a start and end time, and an on/off switch. For example, Work: Mon–Fri 9 AM–5 PM, and Sleep: every day 10 PM–7 AM.
2. **Every schedule locks the platforms the same way** (decided), as sleep mode does today:
   - every platform's picked app;
   - post mode, which can't start, and a running session ends;
   - Social Rewind's filtered view of every platform.
   - Schedules may overlap: something is locked if any running schedule covers it.
3. **Extra apps per schedule** (decided). Each schedule can also lock any other apps, app categories (e.g. Games) or websites, picked with Apple's app picker (`FamilyActivityPicker`).
   - Social Rewind only gets opaque tokens and never learns which apps were picked.
   - The platforms are always included and can't be left out of a schedule.
4. **Sleep mode becomes a schedule** (decided). Existing `SleepSettings` migrate to a schedule named "Sleep", keeping its on/off state. The Sleep tab becomes **Focus**.
5. **PIN for a short break** (decided).
   - During a schedule, "Use PIN" (in the filtered view's blocked screen, Home, and the shield's second button) asks for the settings PIN.
   - The right PIN starts a **15-minute break**. The schedule then locks again on its own; a notification warns a minute before.
   - **During a break, the filtered view opens** (decided). The platforms' real apps stay shielded and post mode stays unavailable.
   - **Extra apps unlock for the break too** (decided), then lock again when it ends.
   - A break never outlives the session it paused: it ends at the schedule's end at the latest.
6. **A PIN is required.** Adding the first schedule asks the user to set a settings PIN if there isn't one, since breaks need it. The migrated Sleep schedule keeps working without one, but "Use PIN" shows "Set a PIN in Settings" until there is one.
7. **Editing** keeps sleep mode's rule, applied to the union of all enabled schedules:
   - adding a schedule, turning one on, lengthening one or adding extra apps is free;
   - deleting, turning off, shortening or moving one needs the PIN if any minute of the week stops being covered;
   - removing extra apps from a schedule needs the PIN too.

## Design

### RewindCore
- `FocusSchedule`: `id` (UUID), `name`, `window: WeeklyWindow`, `enabled`. Extra apps aren't in RewindCore, since tokens are FamilyControls types. They're saved in `SharedStore` per schedule id, like a platform's selection. `FocusSettings`: `[FocusSchedule]` plus `breakMinutes` (15).
  - It decodes tolerantly. If there's no focus data but there is old `SleepSettings`, it migrates once to a "Sleep" schedule.
  - `interval(containing:)` returns the running session: the union of overlapping schedules, ending at the last of their ends. `running(at:)` lists which are running, for copy ("Work until 5:00 PM").
- `LockPolicy`:
  - `sleep` becomes `focus`, and `LockStatus.Reason.sleep` becomes `.focus(name)`.
  - A **focus break** is a new `TemporaryUnlock` reason, clamped to the session's end.
  - The break only affects `BrowserAccess`. The shield stays up, since the real app stays locked.
  - Precedence: focus (unless on a break, and then only for the filtered view) > post mode / sign-in > unlock window > locked.
- `SettingsLock.focus(from:to:)`: loosens when the union of enabled schedules' `minutesOfWeek` loses any minute.
- `ActivityPlan`, using fewer activities:
  - The monitor only re-evaluates `LockPolicy` at each boundary (`DeviceActivityMonitorExtension`), so an extra trigger on a day the schedule doesn't run is harmless.
  - So every schedule, and every unlock window, can use **one daily activity per distinct start/end time**, whatever its weekdays. Identical times share one.
  - That turns Mon–Fri 9–5 from 5 activities into 1, and gives about 12 or more schedules in practice.
  - Past the budget, the form says so (as `sleepFits` does today).
  - Unlock windows move to the same scheme, which frees space for them too.
  - Device check: a daily activity crossing midnight still fires at both ends (sleep mode already relies on this for every-day windows).

### Shield (`ShieldState`)
- While a session runs, it shields the platforms' apps plus the union of every running schedule's extra apps, categories (`shield.applicationCategories`) and web domains.
- During a break, the extra apps come off and the platforms' apps stay on.
- A break pauses the whole session, every overlapping schedule included.
- ManagedSettings shields at most **50 apps** per store. The picker warns when the platforms and every schedule's extra apps would go over that. Categories don't count toward it.
- On an extra app, the lock screen says "Locked by Work until 5:00 PM" with "Close" and "Take a break". There's no "Open in Social Rewind", since there's no filtered view.

### App
- The **Focus tab**:
  - a card per schedule (name, days, time, switch, "On now, until 5:00 PM");
  - "Add schedule" with Work (Mon–Fri 9–5), Sleep (every day 10 PM–7 AM) or Custom;
  - a schedule screen for name, days, time and "Also lock" (Apple's picker, showing "3 apps, 1 category"), plus Delete (needs the PIN);
  - the explanation card says what a schedule locks and how breaks work.
- **Home:** a pill such as "Work until 5:00 PM" and a "Use PIN" button while a schedule runs, then "Break · 12 min left".
- **Shield:** the subtitle names the schedule. The second button says "Take a break". It opens Social Rewind through the existing handoff, where the PIN is asked for.
- **Blocked screen in the filtered view:** "Work until 5:00 PM" with "Use PIN".
- **Notifications:** a minute before a break ends.

### Docs
- An ADR for focus schedules, superseding the parts of 0014 it replaces.
- Device checks in `docs/spikes/instagram-checklist.md`.
- The roadmap.

## Steps (one branch, one PR)
1. RewindCore: `FocusSchedule`/`FocusSettings` with migration, the policy, `SettingsLock` (including removed-token checks over any `Hashable`) and `ActivityPlan` changes, and tests.
2. Store and model: replace `sleep` with `focus`, add breaks and the notification.
3. UI: the Focus tab, schedule form with the extra-apps picker, Home, the blocked screen, then the shield copy and action for platforms and extra apps.
4. Docs, then a TestFlight build.

## Later
- **iPhone Focus filters:** let the system's own Focus (e.g. Work) switch a schedule on, through App Intents' `SetFocusFilterIntent`. On-device, no server.
- Per-schedule choices, e.g. Work allows *DMs only*. Not now (decided: the same for all).
- Setting the break length, and limiting breaks per session.
