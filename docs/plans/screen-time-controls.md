# Plan: unlock windows, post mode, sleep mode and time limits

**Status:** built (2026-12-01) in PRs #35–#39, ADRs 0010–0014. Waiting on the device checks in `docs/spikes/instagram-checklist.md`. Instagram first. Every piece is per platform unless it says otherwise.

## What exists today
- A locked platform's native app is shielded all day, every day (`ShieldManager`, `AppModel.applyShields`). The only switch is the lock toggle in Locked apps, behind the settings PIN.
- The shield's primary button opens the filtered browser (ADR 0009). The secondary button only closes the shield.
- The only timed unlock is the **sign-in unlock** (`AppModel.unlockForSignIn`). It lives in memory, ends when the user comes back to Social Rewind, and has a 16-minute `DeviceActivity` backstop.
- `DeviceActivityMonitorExtension` only re-locks after a sign-in unlock. Sleep mode and time limits are TODOs.
- Scroll reminders nudge inside the filtered browser and enforce nothing.

## What we're building
1. **Locked by default, with unlock windows.** The native app stays locked unless the user sets **unlock windows**: a start time, an end time and the weekdays it applies to (for example 12:00–12:30 on weekdays). The app is unshielded only inside a window. A family administrator will set these later (see "Family mode" in the roadmap), so the settings are one value that could sync as a unit.
2. **Post mode.** Opens the real Instagram app for a set time, for things the web can't do (posting, editing a post, full Reels).
   - **Off by default.** Turning it on needs the settings PIN.
   - **Time limit:** how long a session lasts. A longer limit needs the PIN; a shorter one doesn't.
   - **Started from** Home (a button on the platform's row) or the shield's **secondary button** ("Use Instagram for 10 min"). Never from the filtered browser, per ADR 0005.
   - **10-second countdown** before it unlocks. Leaving the countdown cancels it.
   - When the time is up, the app is shielded again. A notification warns a minute before. The user can end it early from Home.
   - Coming back to Social Rewind does **not** end it, unlike the sign-in unlock.
3. **Sleep mode.** A nightly window (start, end, weekdays) when everything is locked: the native apps *and* Social Rewind's filtered browser. Unlock windows and post mode don't apply during it.
4. **Daily time limits.** N minutes a day in a platform's filtered browser. A warning comes a minute before. At the limit the browser closes and shows "Limit reached for today", until midnight.

## Design

### One lock policy, in RewindCore
Today two places decide what's shielded:
- **The app** (`AppModel.applyShields`) knows about in-memory sign-in unlocks.
- **The extension** (`ShieldState.reapplyAll`) knows only which platforms are locked.

With windows and timed unlocks, either side would re-shield in the middle of a window. So:
- **`LockPolicy`** (RewindCore, pure Swift, `swift test`) takes the time, a calendar, the saved settings and the active temporary unlocks. It returns each platform's state: `locked(reason, until:)` or `unlocked(reason, until:)`. Reasons: `.always`, `.sleep`, `.window`, `.postMode`, `.signIn`.
- **Temporary unlocks** (post mode and sign-in) are saved in the App Group with an expiry date, so the extension sees them.
- **Every shield change goes through one function** in `Shared/` that evaluates the policy and writes `ManagedSettingsStore`. The app calls it on launch, on returning to the foreground and after any change. The extension calls it on every `intervalDidStart` / `intervalDidEnd`, whichever activity fired. Screen Time events only mean "wake up and recompute". Which event fired doesn't matter, so a missed or out-of-order event can't leave the wrong state.
- **Precedence:** sleep > temporary unlock (post mode, sign-in) > unlock window > locked. Post mode can't start during sleep, and sleep starting ends post mode.
- **The shield screen** (`ShieldConfigurationExtension`) reads the same policy to say what's next: "Opens at 12:00", or "Sleep mode until 7:00".

### Screen Time schedules
- **Unlock windows:** a repeating `DeviceActivitySchedule` per window per weekday, or one daily schedule when it applies every day. The extension recomputes at each start and end.
- **Post mode:** a one-off schedule that ends when the session does. Every interval lasts 16 minutes, a minute over Screen Time's minimum. So for sessions under 16 minutes it starts in the past, with a 16-minute backup from now (`PostModeSchedule`). The app schedules the "1 minute left" and "locked again" notifications itself when the session starts; the extension isn't involved.
- **Sleep:** one repeating schedule per weekday. The filtered browser enforces it in the app (see below).
- **Activity names** carry their kind and platform (`window.instagram.3.2`, `post.instagram`, `signin.instagram`, `sleep.2`), so changing the settings can stop exactly the old ones.
- **Re-registering:** when settings change, stop every activity we own and register the new set.

### Post mode from the shield
The shield can't show a countdown, and an extension may not be able to start a schedule. So the secondary button hands off to the app, like the primary button:
- `ShieldHandoff` gets an intent: `.openBrowser` (today) or `.postMode`.
- The extension answers `openParentalControlsApp`.
- The app shows the countdown, unlocks, then opens the native app through its URL scheme (`Platform.nativeAppURL`, as the sign-in unlock does).
- When post mode is off, during sleep, or on iOS without `openParentalControlsApp`, the secondary button stays "Close". The shield reads the settings to choose its label.

### Filtered browser limits (in the app, not Screen Time)
The roadmap and the extension's comments planned for Screen Time to enforce these, and for sleep mode to shield Social Rewind itself. This plan enforces them in the app instead. That's a design choice, and it changes the earlier intent:
- Screen Time works on app tokens. We expect it couldn't tell Instagram time in our browser apart from time in the rest of Social Rewind (a device check below).
- Shielding Social Rewind would also lock its Settings and the PIN screen.

How:
- Foreground time is measured from timestamps: a visit starts when the browser appears or the app becomes active, and ends when either goes away. The elapsed time is added to a per-day, per-platform count next to `ViewStats`. Counting `BrowserController.minuteElapsed` ticks instead would miss every visit under a minute, so reopening would dodge the limit. The tick only drives the one-minute warning.
- Opening a platform past its limit, or during sleep, shows a block screen instead of the browser. The deep link and shield handoff land on that screen too.
- This is friction, not security, like the PIN. Deleting the app undoes it. ADR 0005's note on the device clock applies here too.

### PIN rules (extend `Loosening`)
Following ADR 0005, only loosening asks for the PIN:
| Setting | Loosens (needs PIN) | Tightens (no PIN) |
|---|---|---|
| Unlock windows | add one, lengthen one, add a weekday | remove, shorten, drop a weekday |
| Post mode | turn on, longer limit | turn off, shorter limit |
| Sleep mode | turn off, shorten, drop a weekday | turn on, lengthen, add a weekday |
| Daily time limit | raise or remove | add or lower |

Starting a post-mode session doesn't need the PIN; the countdown is the friction. Ending one early never does.

### Settings shape
- `ScreenTimeSettings` in RewindCore, saved in `SharedStore`. It holds per-platform windows, post mode (on/off and limit) and the daily limit, plus the global sleep schedule.
- `TemporaryUnlock`, in its own App Group key: platform, reason, start, expiry.
- `BuildFeatures.screenTime` hides the native-app parts in the TestFlight preview. Time limits and sleep for the filtered browser still work there.

## Phases
Each phase is one branch and PR, each with its own ADR (0010–0014).
1. **Lock policy foundation** (`ios/lock-policy`). Covers `LockPolicy` with tests, persisted temporary unlocks, the single shield-apply function used by the app and the extension, and moving the sign-in unlock onto it. Users see no change.
2. **Unlock windows** (`ios/unlock-windows`). Covers the settings, the PIN rules, the editor in Locked apps, the schedules, and the shield's "Opens at …" text.
3. **Post mode** (`ios/post-mode`). Covers the setting (off by default), the Home button, the shield's secondary button with the handoff intent, the countdown, the expiry schedule, the warning notification and ending early.
4. **Daily time limits** (`ios/time-limits`). Covers the per-day minutes, the warning, the block screen and the PIN rules.
5. **Sleep mode** (`ios/sleep-mode`). Covers the schedule, the browser block screen, precedence over windows and post mode, and the shield text.

## Device checks (Screen Time doesn't work in the Simulator)
Check these on a phone before relying on them, in this order:
- **Short sessions.** Schedules must last at least 15 minutes, so a 5- or 10-minute post mode needs a workaround:
  - a schedule that started in the past and ends at now + limit; or
  - a `DeviceActivityEvent` usage threshold on the app's own token, which counts minutes used rather than clock time.

  If neither works, limits start at 15 minutes.
- **Midnight.** Windows and sleep schedules that cross midnight start and end on the right days. A post-mode session started at 23:55 crosses midnight too.
- **Shield refresh.** The shield's text and secondary-button label change after the settings or the time change, not only when the shield first appears.
- **Counting Social Rewind with Screen Time.** Whether picking Social Rewind in the app picker could give per-platform time at all. If it could, revisit in-app enforcement.
- **Activity cap.** How many activities can be monitored at once (reportedly about 20). Windows × weekdays can exceed it, so the editor may need a cap or daily schedules.
- **Extension reliability.** `intervalDidStart` / `intervalDidEnd` fire while the phone is locked or the app is killed, and the extension can read the App Group and write the shield inside its memory limit.
- **Secondary button.** It can answer `openParentalControlsApp`, and the handoff intent reaches the app.
- **Warning notification.** One posted from the monitor extension is delivered.

## Settled (2026-12-01)
1. **Shortening post mode's limit** needs no PIN. Only a longer limit does, per ADR 0005.
2. **No daily cap** on post-mode sessions, and no cooldown, for now. Revisit after testing on a device.
3. **Post-mode time doesn't count toward the daily limit.** The daily limit covers the filtered browser; post mode has its own limit.
