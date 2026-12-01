# 0010: One lock policy decides what's shielded

**Status:** accepted (2026-12-01). Plan: [plans/screen-time-controls.md](../plans/screen-time-controls.md).

## Context
Two places used to decide which native apps were shielded:
- `AppModel.applyShields` knew about sign-in unlocks, but only in memory.
- The DeviceActivityMonitor extension's `ShieldState.reapplyAll` knew only which platforms were locked.

Unlock windows, post mode and sleep mode all change the shield over time, often while the app isn't running. With two deciders, a re-shield from either side would undo an unlock the other side knew about.

## Decision
- **`LockPolicy`** (RewindCore, pure Swift, unit-tested) decides each platform's `LockStatus` at a given moment from the saved settings and the active `TemporaryUnlock`s.
- **Temporary unlocks** (sign-in now; post mode next) are saved in the App Group with their end dates.
- **`ShieldState.apply`** is the only code that writes `ManagedSettingsStore`.
  - The app calls it after every change, on launch and whenever it becomes active.
  - The extension calls it on every interval start and end, whichever activity fired, evaluated 5 seconds late in case the system wakes it a moment early.
- **Screen Time events only mean "recompute".** Because the outcome depends only on the clock and the saved state, a missed, late or out-of-order event can't leave the wrong state behind.
- **The app is the only writer** of settings and unlocks. The extensions only read them.

## Consequences
- The sign-in unlock now survives the app being killed. Returning to Social Rewind ends it on a cold launch too, not only after a background trip.
- The shield is written more often (on each return to the app). The write is cheap and idempotent.
- Like the PIN's waits (ADR 0005), the policy trusts the device clock.
