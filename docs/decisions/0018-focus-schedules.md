# 0018: Focus schedules replace sleep mode

**Status:** accepted (2026-12-06). Supersedes ADR 0014. Plan: [plans/focus-schedules.md](../plans/focus-schedules.md). The maintainer approved the design on a canvas.

## Context
Sleep mode was one nightly window. The maintainer wanted any number of schedules (for example Work, Mon–Fri 9–5), each able to lock apps beyond the platforms, with the PIN as the only way through during one.

## Decision
- **Schedules.** `FocusSettings` holds any number of `FocusSchedule`s, each with a name, a `WeeklyWindow` and an on/off switch. Overlapping or back-to-back schedules make one session, which ends with the last of them.
- **What a schedule locks.** The same for every schedule:
  - every platform's picked app, even at its unlock times or with its lock off;
  - post mode, which can't start, and a running session ends;
  - Social Rewind's filtered view;
  - plus any **extra apps**, categories or websites picked for that schedule with `FamilyActivityPicker`, saved per schedule id as opaque tokens.
- **Extra apps get their own `ManagedSettingsStore`** (`socialRewindFocus`), cut to 50 apps, 50 websites and 50 categories. Screen Time reportedly shields nothing at all past 50, and a separate store means that can never undo the platforms' shields. Picked categories shield the category's websites too.
- **Breaks.**
  - "Take a break" always asks for the settings PIN (`requirePin`, even just after it was entered), and is only offered when a PIN exists.
  - A break lasts 15 minutes, never past the session's end. It opens the filtered view and the extra apps. The platforms' own apps and post mode stay locked.
  - It's saved as its own `FocusBreak`, not a `TemporaryUnlock`, so it can never unlock a platform's app. It only counts while a session runs, so a schedule turned off mid-break leaves nothing behind.
  - Its end is guarded by its own one-off Screen Time activities (laid out like post mode's), so the extra apps lock again with the app closed. Notifications warn a minute before and at the end.
- **Editing.** Adding, turning on, lengthening and renaming are free. The PIN is needed when any enabled schedule is deleted, turned off, shortened or moved, judged per schedule (`Loosening.focus`), or when apps are taken out of an enabled schedule. Judging per schedule matters: deleting one of two identical schedules loses no minute of their union but may unlock its extra apps.
- **Migration.** Saved sleep mode becomes a schedule named "Sleep" with a fixed id, on or off as it was. `SharedStore.focus` does this on read, so the extensions see the same schedules before the app is first opened after the update.
- **Screen Time slots.**
  - The monitor only re-evaluates `LockPolicy`, so an extra wake-up on a day a schedule doesn't run is harmless.
  - Every window, whether a focus schedule or an unlock time, now uses **one daily activity named after its times** (`time.0900-1700`), whatever its weekdays, and windows with the same times share one. A weekday schedule takes one slot instead of five.
  - Syncing still stops the old `window.` and `sleep.` activities.
- **Lock screen.**
  - During a session it says "Locked by Work", with **Close** and **Take a break**. The break opens Social Rewind through a `.focusBreak` handoff, where the PIN is asked for.
  - On a break, a platform's shield offers its filtered view again.
  - The buttons are decided from the policy when tapped, not from the label, which can be out of date. Apps shielded through a category are handled too.
  - **Close is the primary button in every focus layout**, on a break too ("Open in Social Rewind" is then the secondary one). iOS kept showing the pre-break lock screen on instagram.com during a break, so the buttons act by position (`LockPolicy.shieldResponse`, tested): a stale "Take a break" on a break opens the filtered view, and a stale "Open in Social Rewind" after one asks for a new break. `ShieldState.apply` also takes the platforms' shield off and back on when a break starts or ends, to make iOS redraw it. On device the app's lock screen did switch to the break layout, but Safari kept the old one for instagram.com, even in a new tab, until Safari was quit. So **a platform's website gets one focus layout, the same on a break or not**: Close, and "Open in Social Rewind", which takes a break (PIN) or, on one, opens the filtered view.
  - Instagram's app and website stay locked on a break, Safari included: Safari would be Instagram with no filters.
- **Naming.** Focus schedules, on a Focus tab, to stay distinct from the iPhone's own Focus modes.

## Not now
- Letting the iPhone's own Focus (e.g. Work) turn a schedule on, through App Intents' `SetFocusFilterIntent`.
- Different rules per schedule, a settable break length, and a limit on breaks.
