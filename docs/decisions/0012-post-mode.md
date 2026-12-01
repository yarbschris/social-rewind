# 0012: Post mode opens the real app for a set time

**Status:** accepted (2026-12-01). Plan: [plans/screen-time-controls.md](../plans/screen-time-controls.md).

## Context
Some things only work in the real app: posting, editing a post, full Reels. Turning the lock off for that, and remembering to turn it back on, defeats the point.

## Decision
- **Post mode** unlocks a platform's native app for a set time (5–60 minutes, 15 by default). It's **off by default**, per platform, under Locked apps.
- **PIN:** turning it on or choosing a longer limit needs the settings PIN; turning it off or shortening it doesn't (ADR 0005). Starting a session never needs the PIN, and neither does ending one early.
- **Where to start it:**
  - Home's *Post mode* section.
  - The shield's secondary button, which reads "Use Instagram for 15 min" when post mode can start, and "Close" otherwise. The shield can't show a countdown, so the button opens Social Rewind (`openParentalControlsApp`, ADR 0009) with a `ShieldHandoff` whose intent is `.postMode`.
  - **Never** from the filtered browser (ADR 0005).
- **A 10-second countdown** runs before the app unlocks. Cancel, or sending Social Rewind to the background, stops it. When it finishes, the app saves a `TemporaryUnlock` (`.postMode`), applies the shield and opens the native app.
- **Coming back to Social Rewind doesn't end a session**, unlike the sign-in unlock.
- **Re-locking:**
  - A one-off Screen Time interval ends exactly when the session does.
  - Intervals must last 15 minutes. Every one lasts 16, for a minute of margin, so for sessions under 16 minutes (including the default 15) that interval starts in the past, with a backup interval that runs from now for 16 minutes (`PostModeSchedule`).
  - If neither interval starts, the app stays locked.
- **Notifications:** the app schedules "1 minute left" and "locked again" notifications itself when the session starts, and cancels them if it ends early.

## Consequences
- **Unverified:** that Screen Time accepts a start in the past. If it doesn't, sessions under 16 minutes still end at 16 minutes through the backup interval, or as soon as Social Rewind next runs. The device checklist covers it.
- There's no daily cap or cooldown for now (decided 2026-12-01). The countdown is the friction. Revisit after testing.
- Post-mode time doesn't count toward the filtered browser's daily limit.
